import Foundation
import HFRClient
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// A forum side answering from scripts (no session exists here: nothing can reach the forum), recording its calls.
actor FakeMPStorageRemote: MPStorageRemote {
    enum Call: Equatable { case find, read(Int), save, create }

    private(set) var calls: [Call] = []
    var thread: Int?
    var text: String
    var failure: MPStorageTransportError?
    /// What `save` alone answers.
    var saveFailure: MPStorageTransportError?
    /// Whether `save` merges with the forum's copy, as LOT-052's transport does (off: `ours` is written as is).
    var merges = false

    init(thread: Int?, text: String = FakeMPStorageRemote.emptyDocument) {
        self.thread = thread
        self.text = text
    }

    /// A `0.1` document with empty sections, as LOT-052 creates it.
    static let emptyDocument = """
        {"data":[{"blacklist":{"list":[]},"bookmarks":{"list":[]},"mpFlags":{"list":[]},"version":"0.1"}]}
        """

    func fail(with failure: MPStorageTransportError?) { self.failure = failure }

    func findThread() async throws(MPStorageTransportError) -> Int? {
        calls.append(.find)
        if let failure { throw failure }
        return thread
    }

    func read(post: Int) async throws(MPStorageTransportError) -> MPStorageSnapshot {
        calls.append(.read(post))
        if let failure { throw failure }
        guard post == thread else { throw .notAddressed }
        return try snapshot()
    }

    func save(
        _ ours: MPStorageDocument, base: MPStorageDocument?, at location: MPStorageLocation, stamp: MPStorageStamp
    ) async throws(MPStorageTransportError) -> MPStorageSaveResult {
        calls.append(.save)
        if let failure = failure ?? saveFailure { throw failure }
        do {
            // LOT-052 merges with the forum's copy before writing (LOT-131's tests turn it on).
            let written = try merges
                ? MPStorageMerge.merge(base: base, ours: ours, theirs: MPStorageCodec.decode(text), stamp: stamp).document : ours
            text = try MPStorageCodec.encodeForWriting(written)
        } catch {
            throw .invalidDocument
        }
        return MPStorageSaveResult(snapshot: try snapshot(), conflicts: [], wrote: true)
    }

    func create(stamp: MPStorageStamp) async throws(MPStorageTransportError) -> MPStorageCreation {
        calls.append(.create)
        if let failure { throw failure }
        thread = thread ?? 99
        return .created(try snapshot())
    }

    private func snapshot() throws(MPStorageTransportError) -> MPStorageSnapshot {
        guard let thread, let document = try? MPStorageCodec.decode(text) else { throw .invalidDocument }
        return MPStorageSnapshot(
            location: MPStorageLocation(post: thread, numreponse: 1, editURL: URL(fileURLWithPath: "/edit")), text: text,
            document: document
        )
    }
}

/// A login state the tests flip.
final class MPStorageLogin: @unchecked Sendable {
    private let lock = NSLock()
    private var flag = true
    var value: Bool {
        get { lock.withLock { flag } }
        set { lock.withLock { flag = newValue } }
    }
}

@MainActor
struct MPStorageSyncModelTests {
    nonisolated static let now = Date(timeIntervalSince1970: 1_800_000_000)
    nonisolated static let account = "Alice"

    struct Fixture {
        let model: MPStorageSyncModel
        let remote: FakeMPStorageRemote
        let settings: InMemorySettingsStore
        let copies: MPStorageCopyStore
        let login: MPStorageLogin

        /// The app's one switch, as another window reads and turns it.
        var appSwitch: MPStorageSwitch { MPStorageSwitch(settings: settings) }
        var persistence: MPStorageCopyPersistence { MPStorageCopyPersistence(store: copies, account: MPStorageSyncModelTests.account) }
    }

    /// The record an earlier build stored for `account`.
    static func recordKey(_ account: String = Self.account) -> String { "mpstorage.\(account.lowercased())" }
    static func record(_ state: MPStorageSyncState) -> SettingRawValue {
        .string(#"{"decidedAt":"2027-01-15T07:59:00Z","state":"\#(state.rawValue)"}"#)
    }

    /// `state` is what an earlier build stored for the account: `.on` gives a switch that is on, anything else one that is off.
    static func make(
        thread: Int?, state: MPStorageSyncState? = nil, copy: MPStorageCopy = MPStorageCopy(),
        text: String = FakeMPStorageRemote.emptyDocument
    ) async throws -> Fixture {
        let remote = FakeMPStorageRemote(thread: thread, text: text)
        let settings = InMemorySettingsStore()
        if let state { settings.setRawValue(record(state), forKey: recordKey()) }
        let copies = MPStorageCopyStore(persistence: InMemorySmallStorePersistence<MPStorageCopyDocument>())
        try await copies.save(copy, for: account)
        let login = MPStorageLogin()
        let model = MPStorageSyncModel(
            account: account,
            sync: MPStorageSync(remote: remote, persistence: MPStorageCopyPersistence(store: copies, account: account)),
            appSwitch: MPStorageSwitch(settings: settings), isLoggedIn: { login.value }, clock: { now }
        )
        return Fixture(model: model, remote: remote, settings: settings, copies: copies, login: login)
    }

    // MARK: Start

    /// Nothing turns the storage on by itself: with the switch off, a thread is not even looked for (#2035).
    @Test(arguments: [MPStorageSyncState?.none, .unasked, .declined, .off])
    func withTheSwitchOffNothingIsFetchedAtStart(_ state: MPStorageSyncState?) async throws {
        let fixture = try await Self.make(thread: 7, state: state)
        await fixture.model.start()
        #expect(await fixture.remote.calls.isEmpty)
        #expect(!fixture.model.isOn && !fixture.model.asksCreation)
        #expect(!fixture.appSwitch.isOn)
    }

    @Test func anOnAccountSyncsAtStartOnlyOnce() async throws {
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.model.start()
        await fixture.model.start()
        #expect(await fixture.remote.calls == [.read(7)])
        #expect(fixture.model.lastSync == Self.now)
    }

    @Test func aFailedStartRunsAgainAtTheNextAppearance() async throws {
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.remote.fail(with: .network(.offline))
        await fixture.model.start()
        #expect(fixture.model.lastSync == nil)
        await fixture.remote.fail(with: nil)
        await fixture.model.start()
        #expect(await fixture.remote.calls == [.read(7), .read(7)])
        #expect(fixture.model.lastSync == Self.now)
        #expect(fixture.model.status == .idle)
    }

    /// A search that did not read the whole MP list asks nothing: the thread may exist past the limit (legacy would ask).
    @Test func aSearchAtItsLimitIsNotRunAgainAndAsksNothing() async throws {
        let fixture = try await Self.make(thread: nil, state: .on)
        await fixture.remote.fail(with: .searchLimitReached(pages: 50))
        await fixture.model.start()
        await fixture.model.start()
        #expect(await fixture.remote.calls == [.find])
        #expect(!fixture.model.asksCreation && fixture.model.isOn)
        #expect(fixture.model.status == .failed("Le MP de stockage n'a pas été trouvé dans les 50 premières pages de MP."))
    }

    @Test func aMissingThreadIsNotSearchedAgainAtEachAppearance() async throws {
        let fixture = try await Self.make(thread: nil, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.model.start()
        await fixture.model.start()
        #expect(await fixture.remote.calls == [.read(7), .find])
        #expect(fixture.model.threadMissing)
        #expect(fixture.model.asksCreation, "legacy asks when the storage thread is gone (MPStorage.m:837-848)")
    }

    /// The switch is the app's: an account without a storage thread is asked at its first start (`MPStorage.m:88-91`).
    @Test func anAccountWithoutAThreadIsAskedWhileTheSwitchIsOn() async throws {
        let fixture = try await Self.make(thread: nil, state: .on)
        await fixture.model.start()
        #expect(fixture.model.asksCreation)
        #expect(await fixture.remote.calls == [.find], "asked, nothing written")
        await fixture.model.answerCreation(true)
        #expect(await fixture.remote.calls == [.find, .create])
        #expect(fixture.model.isOn && !fixture.model.threadMissing && fixture.model.status == .idle)
    }

    /// A network failure asks nothing, where legacy asks and « OK » can create a second thread.
    @Test func aSearchThatFailedAsksNothing() async throws {
        let fixture = try await Self.make(thread: nil, state: .on)
        await fixture.remote.fail(with: .network(.offline))
        await fixture.model.start()
        #expect(!fixture.model.asksCreation && fixture.model.isOn)
    }

    @Test func loggedOutNothingIsFetched() async throws {
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7))
        fixture.login.value = false
        await fixture.model.start()
        #expect(await fixture.remote.calls.isEmpty)
    }

    // MARK: Réglages

    @Test func switchingOnWithAThreadTurnsOn() async throws {
        let fixture = try await Self.make(thread: 7, state: .off)
        await fixture.model.setEnabled(true)
        #expect(fixture.model.isOn)
        #expect(!fixture.model.asksCreation)
        #expect(await fixture.remote.calls.contains(.create) == false)
    }

    @Test func switchingOnWithoutAThreadAsksBeforeCreating() async throws {
        let fixture = try await Self.make(thread: nil, state: .off)
        await fixture.model.setEnabled(true)
        #expect(fixture.model.asksCreation)
        #expect(!fixture.model.isOn)
        #expect(await fixture.remote.calls == [.find])
        await fixture.model.answerCreation(true)
        #expect(fixture.model.isOn)
        #expect(!fixture.model.asksCreation)
        #expect(await fixture.remote.calls == [.find, .create])
    }

    /// « Annuler » turns the storage off, for the app (`MPStorage.m:126-130`), without a second question.
    @Test(arguments: [MPStorageSyncState.off, .on])
    func cancellingTheCreationTurnsTheStorageOff(_ state: MPStorageSyncState) async throws {
        let fixture = try await Self.make(thread: nil, state: state)
        if state == .on { await fixture.model.start() } else { await fixture.model.setEnabled(true) }
        #expect(fixture.model.asksCreation)
        await fixture.model.answerCreation(false)
        #expect(!fixture.model.isOn && !fixture.appSwitch.isOn && !fixture.model.asksCreation)
        #expect(fixture.model.status == .idle && fixture.model.warning == nil && fixture.model.switchError == nil)
        #expect(await fixture.remote.calls == [.find])
    }

    /// `MPStorage.m:103-110, 762-764`: the storage goes off and says why. A thread HFR may have created is found by the next
    /// switch-on, which searches first.
    @Test func aFailedCreationTurnsTheStorageOffAndSaysSo() async throws {
        let fixture = try await Self.make(thread: nil, state: .on)
        await fixture.model.start()
        await fixture.remote.fail(with: .posting(.rejected(message: nil)))
        await fixture.model.answerCreation(true)
        #expect(!fixture.model.isOn && !fixture.appSwitch.isOn)
        #expect(fixture.model.warning == "Failed to create MPStorage : La synchronisation du stockage MP a échoué.")
    }

    @Test func aSwitchOnThatFailsStaysOffAndSaysSo() async throws {
        let fixture = try await Self.make(thread: 7, state: .off)
        await fixture.remote.fail(with: .network(.offline))
        await fixture.model.setEnabled(true)
        #expect(!fixture.model.isOn && !fixture.model.asksCreation)
        #expect(fixture.model.switchError == "Échec de l'initialisation du MP storage.")
        #expect(fixture.model.status == .failed("Réseau indisponible : la synchronisation reprendra plus tard."))
    }

    @Test func switchingOffDeletesNothing() async throws {
        let copy = MPStorageCopy(post: 7, base: FakeMPStorageRemote.emptyDocument, lastSync: Self.now)
        let fixture = try await Self.make(thread: 7, state: .on, copy: copy)
        await fixture.model.setEnabled(false)
        #expect(!fixture.model.isOn && !fixture.appSwitch.isOn)
        #expect(fixture.settings.rawValue(forKey: Self.recordKey()) == Self.record(.on), "the old record is left as it was")
        #expect(await fixture.copies.copy(for: Self.account) == copy)
        #expect(await fixture.remote.calls.isEmpty)
    }

    @Test func switchingOnLoggedOutSaysSo() async throws {
        let fixture = try await Self.make(thread: 7, state: .off)
        fixture.login.value = false
        await fixture.model.setEnabled(true)
        #expect(fixture.model.switchError == "Vous devez être identifié sur le forum pour activer le MP storage.")
        #expect(!fixture.model.isOn)
        #expect(await fixture.remote.calls.isEmpty)
    }

    @Test func aMissingThreadIsSaid() async throws {
        let fixture = try await Self.make(thread: nil, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.model.resync()
        #expect(fixture.model.threadMissing)
        #expect(fixture.model.status == .failed("Le MP de stockage est introuvable."))
    }

    @Test(arguments: [MPStorageSyncState.unasked, .declined, .off])
    func resyncContactsNothingUnlessOn(_ state: MPStorageSyncState) async throws {
        let fixture = try await Self.make(thread: 7, state: state, copy: MPStorageCopy(post: 7))
        await fixture.model.resync()
        #expect(await fixture.remote.calls.isEmpty)
    }

    @Test func aNetworkFailureIsSaidWithoutDetails() async throws {
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.remote.fail(with: .network(.offline))
        await fixture.model.resync()
        #expect(fixture.model.status == .failed("Réseau indisponible : la synchronisation reprendra plus tard."))
    }

    // MARK: Writes (LOT-131, LOT-132)

    /// The switch is one for every window of the app (LOT-146): turned off elsewhere, nothing is written here.
    @Test func theSwitchTurnedInAnotherWindowIsTaken() async throws {
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.model.start()
        fixture.appSwitch.set(false)
        fixture.model.reloadSwitch()
        #expect(!fixture.model.isOn && fixture.model.document(for: .bookmarks) == nil)
        fixture.appSwitch.set(true)
        fixture.model.reloadSwitch()
        await fixture.model.start()
        #expect(await fixture.remote.calls == [.read(7), .read(7)], "read again at the next appearance")
    }

    /// One switch for every account: the second one follows it, whatever an earlier build stored for it.
    @Test func anotherAccountFollowsTheSameSwitch() async throws {
        let fixture = try await Self.make(thread: 7, state: .on)
        fixture.settings.setRawValue(Self.record(.declined), forKey: Self.recordKey("Bob"))
        let other = MPStorageSyncModel(
            account: "Bob", sync: MPStorageSync(remote: fixture.remote, persistence: fixture.persistence),
            appSwitch: fixture.appSwitch, isLoggedIn: { true }, clock: { Self.now }
        )
        #expect(other.isOn)
        await other.setEnabled(false)
        fixture.model.reloadSwitch()
        #expect(!fixture.model.isOn)
    }

    @Test func anEditIsWrittenWhileOn() async throws {
        let fixture = try await Self.make(
            thread: 7, state: .on, copy: MPStorageCopy(post: 7, base: FakeMPStorageRemote.emptyDocument)
        )
        let changed = await fixture.model.edit(.ignoreList) { document, stamp in
            try document.addBlocklistEntry(username: "user9", stamp: stamp)
        }
        #expect(changed)
        #expect(await fixture.remote.calls == [.read(7), .save])
        #expect(fixture.model.document?.data.first?.blocklist?.list.map(\.username) == ["user9"])
    }

    @Test func noEditWhileNotOn() async throws {
        let fixture = try await Self.make(
            thread: 7, state: .declined, copy: MPStorageCopy(post: 7, base: FakeMPStorageRemote.emptyDocument)
        )
        let changed = await fixture.model.edit(.ignoreList) { document, stamp in
            try document.addBlocklistEntry(username: "user9", stamp: stamp)
        }
        #expect(!changed)
        #expect(await fixture.copies.copy(for: Self.account)?.pending == nil)
    }

    // MARK: Flags

    static func flagged(_ flags: [MPStorageMPFlag]) throws -> String {
        var document = try MPStorageCodec.decode(FakeMPStorageRemote.emptyDocument)
        for flag in flags { _ = try document.upsertMPFlag(flag, stamp: MPStorageStamp(date: now)) }
        return try MPStorageCodec.encodeForWriting(document)
    }

    @Test func flagsShowOnlyOnGroupRowsWhileOn() async throws {
        let text = try Self.flagged([MPStorageMPFlag(topic: 31, pValue: "1", href: "t555", page: 2), MPStorageMPFlag(topic: 30, page: 1)])
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7, base: text), text: text)
        await fixture.model.start()
        #expect(fixture.model.flag(for: messageThread(31, group: true))?.href == "t555")
        #expect(fixture.model.flag(for: messageThread(30)) == nil) // one-to-one
        await fixture.model.setEnabled(false)
        #expect(fixture.model.flag(for: messageThread(31, group: true)) == nil)
    }

    @Test func aFlagWithoutPageIsIgnored() async throws {
        let text = try Self.flagged([MPStorageMPFlag(topic: 31, href: "t555"), MPStorageMPFlag(topic: 32, page: 0)])
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7, base: text), text: text)
        await fixture.model.start()
        #expect(fixture.model.flag(for: messageThread(31, group: true)) == nil)
        #expect(fixture.model.flag(for: messageThread(32, group: true)) == nil)
    }

    @Test func theLastAccessIsNeverUntilASync() {
        #expect(MPStorageSettingsRows.lastSyncText(nil) == "Jamais")
    }
}
