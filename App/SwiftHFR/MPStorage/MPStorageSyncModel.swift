import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage
import Observation

/// A LOT-062 edit of the document, as `MPStorageSync.edit(now:_:)` takes it.
typealias MPStorageLocalEdit = @Sendable (inout MPStorageDocument, MPStorageStamp) throws -> Bool

// Port of HFRswift/Swift/AppSettingsView.swift (handleMPStorageToggle, reloadMPStorage) and Classes/MPStorage.m
// (initOrResetMP:fromView:) @ 87fe0d1c. Differences: one state per HFR account, on by itself when the account already has
// a storage thread, the creation question asked when switching on or at the first write, never at launch (GAP-181,
// ADR 0013 §7); a storage message that cannot be read switches the account's storage off, not the app's (`MPStorage.m:888-891`,
// #1717); edits are local first and merged (GAP-182, GAP-183); "Dernier accès" is persisted per account.
/// MPStorage sync of the current account (LOT-130): its state record, its device copy and the sync loop. One model per
/// account session (`RootModel`), so no account's state or document ever shows under another.
@MainActor
@Observable
final class MPStorageSyncModel {
    /// What the model is doing.
    enum Status: Equatable {
        case idle
        case working
        /// The last call failed: why, in French, without document text or pseudos.
        case failed(String)
    }

    /// What a bookmark or blacklist write does (LOT-131, LOT-132 call `writeConsent(for:)` before it).
    enum WriteConsent: Equatable {
        /// The account syncs: edit through `edit(_:_:)`.
        case sync
        /// The list stays on the device (declined, off, unreadable state).
        case deviceOnly
        /// No choice yet: ask, then `answerCreation(_:)`.
        case ask
    }

    /// Who asked to switch on, so the creation question shows where the member is: Réglages, or the root for a first write
    /// (LOT-131: the blocklist can be written from the reader, a profile or the editor).
    enum CreationPrompt: Equatable {
        case settings
        case write
    }

    /// The legacy question (`MPStorage.m:91`), asked before the thread is created.
    static let creationQuestion = "Le MP de stockage n'a pas été trouvé. Voulez-vous qu'il soit créé ?"
    /// The warning of an unreadable storage message (`MPStorage.m:889`, its two misspellings corrected).
    static let unreadableWarning = "Le MP de stockage semble être erroné. La fonctionnalité va être désactivée."
    /// How long a search that found no thread is trusted before `start()` searches again: the search walks the MP list.
    static let searchInterval: TimeInterval = 86_400

    /// `md_user` of the account.
    let account: String
    /// The account's record; nil when the stored value is unreadable (written by a newer build).
    private(set) var record: MPStorageSyncRecord?
    /// The last successful read or write on this device.
    private(set) var lastSync: Date?
    private(set) var status = Status.idle
    /// True once a sync found no storage thread (deleted elsewhere): switching on again asks to create one.
    private(set) var threadMissing = false
    /// True while the warning that an unreadable storage message switched the storage off waits to be read (#1717).
    var warnsUnreadableStorage = false
    /// True while the creation question waits for an answer.
    var asksCreation = false
    /// Where the creation question shows (the last `setEnabled(true, from:)`).
    private(set) var creationPrompt = CreationPrompt.settings
    /// Called after every successful call that found the storage thread and leaves a document (LOT-131 merges the blocklist
    /// there; it checks the state itself): the document shown before the call (nil when none was ever read) and the one
    /// shown after it. Not called after an edit that changed nothing (nothing was written or read).
    @ObservationIgnored var afterSync: (@MainActor (_ before: MPStorageDocument?, _ after: MPStorageDocument) async -> Void)?
    /// The document shown (local edits included), for the MP list flags; nil before the first read. Ungated: LOT-131 and
    /// LOT-132 read their section through `document(for:)`, which honours the function's switch.
    private(set) var document: MPStorageDocument?

    /// The device copy cannot be read: « Repartir de zéro » is offered in Réglages (#1182).
    private(set) var copyIsUnreadable = false

    @ObservationIgnored private let sync: MPStorageSync
    /// Sets the unreadable device copies aside (`.corrupt`, never deleted); nil where there is no way out to offer.
    @ObservationIgnored private let discardCopies: (@Sendable () async throws -> Void)?
    @ObservationIgnored private let states: MPStorageSyncStateStore
    @ObservationIgnored private let isLoggedIn: @Sendable () async -> Bool
    @ObservationIgnored private let clock: @Sendable () -> Date
    @ObservationIgnored private var started = false
    /// A flag was moved in the device copy and not sent yet (#858, `MPStorageSyncModel+Flags.swift`).
    @ObservationIgnored var flagsMoved = false
    /// Whether the last failure was the network's: only then does `start()` run again at the next appearance.
    @ObservationIgnored private var lastFailureWasNetwork = false

    /// Creates the model; nothing is read or fetched before `start()`.
    init(
        account: String, sync: MPStorageSync, states: MPStorageSyncStateStore,
        isLoggedIn: @escaping @Sendable () async -> Bool, clock: @escaping @Sendable () -> Date = { Date() },
        discardCopies: (@Sendable () async throws -> Void)? = nil
    ) {
        self.account = account
        self.sync = sync
        self.discardCopies = discardCopies
        self.states = states
        self.isLoggedIn = isLoggedIn
        self.clock = clock
        record = states.record(for: account)
    }

    /// The model of `account` over its session, the app's settings store and the device copies.
    static func live(account: String, session: HFRSession, settings: any SettingsStore) -> MPStorageSyncModel {
        MPStorageSyncModel(
            account: account,
            sync: MPStorageSync(
                remote: LiveMPStorageRemote(session: session),
                persistence: MPStorageCopyPersistence(store: MPStorageCopyPersistence.liveStore, account: account)
            ),
            states: MPStorageSyncStateStore(settings: settings),
            isLoggedIn: { await session.isLoggedIn() },
            discardCopies: { try await MPStorageCopyPersistence.liveStore.discardUnreadableData() }
        )
    }

    /// « Repartir de zéro », after the member confirmed (#1182): the device copies are set aside as `.corrupt` (never
    /// deleted) and start empty; the next sync reads the forum's document again. Edits not yet sent are in the set-aside file.
    func discardUnreadableCopy() async {
        guard let discardCopies else { return }
        do {
            try await discardCopies()
        } catch {
            status = .failed(UnreadableDataRecovery.failure)
            return
        }
        status = .idle
        // The appearance that met the unreadable copy did nothing else: an `on` account syncs now, as at an appearance.
        started = false
        await start()
    }

    /// Whether sync runs for the account.
    var isOn: Bool { record?.state == .on }

    /// Appearance of the Messages tab or Réglages, once per model; after a network failure it runs again at the next
    /// appearance, as legacy reloaded at each MP list load (`HFRMPViewController.m:32-36`), never after a search that hit its
    /// limit or found no thread (each run would walk the MP list again: the flood limit is shared). The copy is shown, then `on`
    /// syncs and `unasked` looks for a thread (read-only), at most once per `searchInterval` when the last search found none;
    /// found, the account turns `on` (ADR 0013 §7). `declined`, `off` and an unreadable state do nothing.
    func start() async {
        guard !started else { return }
        started = true
        // Only this start's own failure counts: a network failure left by an earlier call (Réglages) must not re-arm it.
        lastFailureWasNetwork = false
        defer { if case .failed = status, lastFailureWasNetwork { started = false } }
        guard let copy = await loadCopy() else { return }
        guard await isLoggedIn() else { return }
        switch record?.state {
        case .on?:
            await run { [self] () async throws(MPStorageSyncError) in try await syncOnce() }
        case .unasked?:
            if let last = copy.lastSearch, clock().timeIntervalSince(last) < Self.searchInterval { return }
            await run { [self] () async throws(MPStorageSyncError) in
                if try await sync.detect(now: clock()) == .found { decide(.on) }
            }
        case .declined?, .off?, nil:
            break
        }
    }

    /// The Réglages toggle. Off: `off`, nothing deleted on the forum or the device. On: the account's thread (cached, else
    /// searched) is read and the account turns `on`; with none, the creation question is asked (`asksCreation`) where
    /// `prompt` says.
    func setEnabled(_ enabled: Bool, from prompt: CreationPrompt = .settings) async {
        guard enabled else {
            decide(.off)
            return
        }
        guard await isLoggedIn() else {
            status = .failed("Vous devez être identifié sur le forum pour activer le MP storage.")
            return
        }
        await run(switchingOn: true) { [self] () async throws(MPStorageSyncError) in
            guard try await sync.detect(now: clock()) == .found else {
                creationPrompt = prompt
                asksCreation = true
                return
            }
            decide(.on)
            threadMissing = false
            // Edits made before (another session of this account) are written now.
            try await syncOnce()
        }
    }

    /// The answer to the creation question: yes creates the thread (LOT-052 searches first, unless this account's own
    /// search found nothing under 2 min ago, #1395) and turns the account `on`; no records `declined` for this account only.
    func answerCreation(_ create: Bool) async {
        asksCreation = false
        guard create else {
            decide(.declined)
            return
        }
        await run(switchingOn: true) { [self] () async throws(MPStorageSyncError) in
            try await sync.create(now: clock())
            decide(.on)
            threadMissing = false
        }
    }

    /// « Resynchroniser MP storage »: reads the forum copy and writes the local edits (only while `on`).
    func resync() async {
        guard isOn else { return }
        await run { [self] () async throws(MPStorageSyncError) in try await syncOnce() }
    }

    /// Whether `function` is on for the account: legacy's single switch governs the blacklist, the bookmarks and the group
    /// flags alike (`MPListView.swift:354-373`, `MessagesView.swift:3582-3606` @ 87fe0d1c, #1727); an unreadable record turns
    /// all off. #859's stored `disabled` list is no longer read.
    func isEnabled(_ function: MPStorageFunction) -> Bool {
        record != nil
    }

    /// Shows the device copy when none is shown yet (a write from the reader before `start()`, LOT-132); no forum request.
    func loadCopyIfNeeded() async {
        if document == nil { _ = await loadCopy() }
    }

    /// Reads the account's record again: another window of the app (LOT-146) has its own model over the same record.
    func reloadRecord() {
        record = states.record(for: account)
    }

    /// What a first write of `function` (bookmark, blacklist entry) does for this account (ADR 0013 §7): a function
    /// switched off stays on the device. The record is read again first: another window may have decided meanwhile.
    func writeConsent(for function: MPStorageFunction) -> WriteConsent {
        reloadRecord()
        guard isEnabled(function) else { return .deviceOnly }
        switch record?.state {
        case .on?: return .sync
        case .unasked?: return .ask
        case .declined?, .off?, nil: return .deviceOnly
        }
    }

    /// Applies a LOT-062 edit of `function`'s section locally, then writes it (LOT-131, LOT-132). Only while `on` and the
    /// function is on; returns whether it changed the document. A failed write keeps the edit for the next sync.
    @discardableResult
    func edit(
        _ function: MPStorageFunction, _ change: @escaping @Sendable (inout MPStorageDocument, MPStorageStamp) throws -> Bool
    ) async -> Bool {
        guard isOn, isEnabled(function) else { return false }
        var changed = false
        await run { [self] () async throws(MPStorageSyncError) in
            changed = try await sync.edit(now: clock(), change)
            guard changed else { return }
            // Local first: the edit shows before the forum exchange, which can take long on a slow network (LOT-132). The
            // merge's "before" was taken when the call began, so `afterSync` still diffs the documents around the call.
            _ = await loadCopy()
            try await syncOnce()
        } merges: {
            // An edit that changed nothing neither read nor wrote: no merge. Per call, never model state (calls overlap).
            changed
        }
        return changed
    }

    /// The document for `function`'s reader (LOT-131, LOT-132): nil unless the account is `on` and the function is on.
    func document(for function: MPStorageFunction) -> MPStorageDocument? {
        isOn && isEnabled(function) ? document : nil
    }

    /// The stored read position of a group conversation (`MPListView.swift:354-373` @ 87fe0d1c), whenever MP storage is `on`
    /// (#1727); nil for a one-to-one conversation and for a flag without a page above 0 (legacy's link would hold `(null)`).
    func flag(for thread: PrivateMessageThread) -> MPStorageMPFlag? {
        guard isOn, isEnabled(.mpFlags), thread.isGroup, let document, let post = thread.summary.topicID?.topic,
              let flag = MPStorageSync.flag(forThread: post, in: document), let page = flag.page, page > 0
        else { return nil }
        return flag
    }

    // The flag the reader moves goes to the device copy first (`moveFlag(of:to:)`, #858, #1727).
    /// Applies `change` to `function`'s section in the device copy only, nothing sent (the next sync sends it); false when it
    /// changed nothing, the account is not `on`, the function is off, or the copy refused it (not read yet, too large).
    func editLocally(_ function: MPStorageFunction, _ change: @escaping MPStorageLocalEdit) async -> Bool {
        guard isOn, isEnabled(function), (try? await sync.edit(now: clock(), change)) == true else { return false }
        _ = await loadCopy()
        return true
    }

    // MARK: Internals

    private func syncOnce() async throws(MPStorageSyncError) {
        threadMissing = try await sync.sync(now: clock()) == .noThread
    }

    private func decide(_ state: MPStorageSyncState) {
        states.set(state, for: account, at: clock())
        record = states.record(for: account)
    }

    /// The forum's storage message is not a readable document: the account's storage goes off with legacy's warning
    /// (`MPStorage.m:888-891` @ 87fe0d1c), so the app never keeps syncing against it. Nothing is deleted; switching on again reads it
    /// again. An account that never chose is not on: nothing changes for it, as legacy, which then read nothing.
    private func switchOffUnreadableStorage() {
        decide(.off)
        warnsUnreadableStorage = true
    }

    /// Runs one call: `working` while it runs, then the copy is shown again and the status says how it went; `afterSync`
    /// follows a success that found the thread, unless `merges` (read once the call is done) says the call read nothing.
    /// `switchingOn`: the call is the member's switch-on, so an unreadable storage message leaves the account `off`.
    private func run(
        switchingOn: Bool = false, _ work: () async throws(MPStorageSyncError) -> Void, merges: () -> Bool = { true }
    ) async {
        // A write can come before `start()` (the reader, a profile): the copy is the "before" of the merge, never nothing.
        if document == nil { _ = await loadCopy() }
        let before = document
        status = .working
        lastFailureWasNetwork = false
        var succeeded = false
        do {
            try await work()
            status = threadMissing ? .failed("Le MP de stockage est introuvable.") : .idle
            succeeded = !threadMissing
        } catch {
            status = .failed(Self.message(for: error))
            if case .transport(.network) = error { lastFailureWasNetwork = true }
            if case .transport(.invalidDocument) = error, isOn || switchingOn { switchOffUnreadableStorage() }
        }
        _ = await loadCopy()
        if succeeded, merges(), let document, let afterSync { await afterSync(before, document) }
    }

    /// Shows the device copy: last sync and document. A copy that cannot be read is said, and nil returned.
    private func loadCopy() async -> MPStorageSyncCopy? {
        do {
            let copy = try await sync.copy()
            copyIsUnreadable = false
            lastSync = copy.lastSync
            document = try? copy.currentText.map(MPStorageCodec.decode)
            return copy
        } catch {
            if case .storage = error { copyIsUnreadable = discardCopies != nil }
            status = .failed(Self.message(for: error))
            return nil
        }
    }

    /// The French message of a failure; never document text or pseudos.
    static func message(for error: MPStorageSyncError) -> String {
        switch error {
        case .storage, .unreadableCopy:
            "La copie locale du stockage MP est illisible."
        case .notLoaded:
            "Le stockage MP n'a pas encore été lu."
        case .document, .transport(.document):
            "Le stockage MP ne peut pas être écrit : caractère non pris en charge ou taille maximale atteinte."
        case .transport(let failure):
            message(for: failure)
        }
    }

    private static func message(for failure: MPStorageTransportError) -> String {
        switch failure {
        case .network:
            "Réseau indisponible : la synchronisation reprendra plus tard."
        case .searchLimitReached(let pages):
            "Le MP de stockage n'a pas été trouvé dans les \(pages) premières pages de MP."
        case .invalidDocument:
            "Le document du stockage MP sur le forum est illisible."
        case .posting(.unconfirmed), .notVerified:
            "Écriture non confirmée : elle sera vérifiée à la prochaine synchronisation."
        case .posting(.notLoggedIn), .list(.notAuthenticated):
            "Connectez-vous pour synchroniser le stockage MP."
        default:
            "La synchronisation du stockage MP a échoué."
        }
    }
}
