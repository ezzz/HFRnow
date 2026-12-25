import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage
import Observation

/// A LOT-062 edit of the document, as `MPStorageSync.edit(now:_:)` takes it.
typealias MPStorageLocalEdit = @Sendable (inout MPStorageDocument, MPStorageStamp) throws -> Bool

// Port of HFRswift/Swift/AppSettingsView.swift (handleMPStorageToggle, `:233-256`; reloadMPStorage) and Classes/MPStorage.m
// (initOrResetMP:fromView:, `:81-145`; parseMPStorage:, `:835-900`) @ 87fe0d1c: one switch for the app, the creation question, and the
// storage off after « Annuler », a failed creation or an unreadable storage message (GAP-181, #1717, #2035). Differences: the
// question is asked only when the MP list was read to its end (legacy asks after a network failure too, which can create a second
// thread); the document is merged, edits are local first (GAP-182, GAP-183); the switch is on after a creation, where legacy's Réglages
// had already put it back to off; "Dernier accès" is persisted per account.
/// MPStorage sync of the current account (LOT-130): its device copy and the sync loop, under the app's one
/// switch. One model per account session (`RootModel`), so no account's document ever shows under another.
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

    /// The legacy question (`MPStorage.m:91`), asked before the thread is created.
    static let creationQuestion = "Le MP de stockage n'a pas été trouvé. Voulez-vous qu'il soit créé ?"
    /// The warning of an unreadable storage message (`MPStorage.m:889`, its two misspellings corrected).
    static let unreadableWarning = "Le MP de stockage semble être erroné. La fonctionnalité va être désactivée."
    /// What a creation that failed says, before its reason (`MPStorage.m:763`).
    static let creationFailure = "Failed to create MPStorage : "
    /// The two refusals of the switch (`AppSettingsView.swift:238, 253`).
    static let loginRequired = "Vous devez être identifié sur le forum pour activer le MP storage."
    static let switchFailure = "Échec de l'initialisation du MP storage."

    /// `md_user` of the account.
    let account: String
    /// The app's one switch as this model last read it (`reloadSwitch`).
    private(set) var isOn: Bool
    /// The last successful read or write on this device.
    private(set) var lastSync: Date?
    private(set) var status = Status.idle
    /// True once a sync found no storage thread, until the member answers the creation question.
    private(set) var threadMissing = false
    /// What the storage went off for, until it is read: an unreadable storage message (#1717) or a creation that failed.
    var warning: String?
    /// Why the switch did not go on, until it is read.
    var switchError: String?
    /// True while the creation question waits for an answer.
    var asksCreation = false
    /// Called after every successful call that found the storage thread and leaves a document (LOT-131 merges the blocklist
    /// there; it checks the switch itself): the document shown before the call (nil when none was ever read) and the one
    /// shown after it. Not called after an edit that changed nothing (nothing was written or read).
    @ObservationIgnored var afterSync: (@MainActor (_ before: MPStorageDocument?, _ after: MPStorageDocument) async -> Void)?
    /// The document shown (local edits included), for the MP list flags; nil before the first read. Ungated: LOT-131 and
    /// LOT-132 read their section through `document(for:)`, which honours the switch.
    private(set) var document: MPStorageDocument?

    /// The device copy cannot be read: « Repartir de zéro » is offered in Réglages (#1182).
    private(set) var copyIsUnreadable = false

    @ObservationIgnored private let sync: MPStorageSync
    /// Sets the unreadable device copies aside (`.corrupt`, never deleted); nil where there is no way out to offer.
    @ObservationIgnored private let discardCopies: (@Sendable () async throws -> Void)?
    @ObservationIgnored private let appSwitch: MPStorageSwitch
    @ObservationIgnored private let isLoggedIn: @Sendable () async -> Bool
    @ObservationIgnored private let clock: @Sendable () -> Date
    @ObservationIgnored private var started = false
    /// A flag was moved in the device copy and not sent yet (#858, `MPStorageSyncModel+Flags.swift`).
    @ObservationIgnored var flagsMoved = false
    /// Whether the last failure was the network's: only then does `start()` run again at the next appearance.
    @ObservationIgnored private var lastFailureWasNetwork = false

    /// Creates the model; nothing is fetched before `start()`. The switch takes its first value from `account`'s old record, once per
    /// device (`MPStorageSwitch.adoptState(of:)`).
    init(
        account: String, sync: MPStorageSync, appSwitch: MPStorageSwitch,
        isLoggedIn: @escaping @Sendable () async -> Bool, clock: @escaping @Sendable () -> Date = { Date() },
        discardCopies: (@Sendable () async throws -> Void)? = nil
    ) {
        self.account = account
        self.sync = sync
        self.discardCopies = discardCopies
        self.appSwitch = appSwitch
        self.isLoggedIn = isLoggedIn
        self.clock = clock
        appSwitch.adoptState(of: account)
        isOn = appSwitch.isOn
    }

    /// The model of `account` over its session, the app's settings store and the device copies.
    static func live(account: String, session: HFRSession, settings: any SettingsStore) -> MPStorageSyncModel {
        MPStorageSyncModel(
            account: account,
            sync: MPStorageSync(
                remote: LiveMPStorageRemote(session: session),
                persistence: MPStorageCopyPersistence(store: MPStorageCopyPersistence.liveStore, account: account)
            ),
            appSwitch: MPStorageSwitch(settings: settings),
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
        // The appearance that met the unreadable copy did nothing else: a storage that is on syncs now, as at an appearance.
        started = false
        await start()
    }

    /// Appearance of the Messages tab or Réglages, once per model; after a network failure it runs again at the next
    /// appearance, as legacy reloaded at each MP list load (`HFRMPViewController.m:32-36`), never after a search that hit its
    /// limit or found no thread (each run would walk the MP list again: the flood limit is shared). The copy is shown, then, with the
    /// switch on, the account's storage is read; without a thread the creation question is asked (`MPStorage.m:81-145`). With the
    /// switch off nothing is looked for: it never goes on by itself.
    func start() async {
        guard !started else { return }
        started = true
        // Only this start's own failure counts: a network failure left by an earlier call (Réglages) must not re-arm it.
        lastFailureWasNetwork = false
        defer { if case .failed = status, lastFailureWasNetwork { started = false } }
        guard await loadCopy() != nil, isOn, await isLoggedIn() else { return }
        await run { [self] () async throws(MPStorageSyncError) in try await syncOnce() }
    }

    /// The Réglages toggle, for every account. Off: nothing is deleted on the forum or the device. On: the account's thread (cached,
    /// else searched) is read and the switch goes on; with none, the creation question is asked (`asksCreation`) and the switch goes on
    /// once the thread exists.
    func setEnabled(_ enabled: Bool) async {
        guard enabled else {
            turn(false)
            return
        }
        guard await isLoggedIn() else {
            switchError = Self.loginRequired
            return
        }
        await run(switchingOn: true) { [self] () async throws(MPStorageSyncError) in
            guard try await sync.detect(now: clock()) == .found else {
                asksCreation = true
                return
            }
            turn(true)
            threadMissing = false
            // Edits made before (another session of this account) are written now.
            try await syncOnce()
        }
        if !isOn, !asksCreation, warning == nil { switchError = Self.switchFailure }
    }

    /// The answer to the creation question. « OK » creates the thread (LOT-052 searches the MP list again just before) and the switch is
    /// on; a creation that fails turns it off and says so. What the device held then goes to the thread: a failure there leaves the
    /// storage on and the edits waiting, as any write. « Annuler » turns it off, for every account (`MPStorage.m:88-130`).
    func answerCreation(_ create: Bool) async {
        asksCreation = false
        threadMissing = false
        guard create else {
            turn(false)
            status = .idle
            return
        }
        var created = false
        await run(switchingOn: true) { [self] () async throws(MPStorageSyncError) in
            let hasEdits = try await sync.create(now: clock())
            turn(true)
            created = true
            if hasEdits { try await syncOnce() }
        }
        guard !created else { return }
        turn(false)
        if warning == nil, case .failed(let reason) = status { warning = Self.creationFailure + reason }
    }

    /// « Resynchroniser MP storage »: reads the forum copy and writes the local edits (only while the switch is on).
    func resync() async {
        guard isOn else { return }
        await run { [self] () async throws(MPStorageSyncError) in try await syncOnce() }
    }

    /// Shows the device copy when none is shown yet (a write from the reader before `start()`, LOT-132); no forum request.
    func loadCopyIfNeeded() async {
        if document == nil { _ = await loadCopy() }
    }

    /// Reads the switch again: another window of the app (LOT-146) has its own model over the same switch. Turned on there, the storage
    /// is read at this window's next appearance.
    func reloadSwitch() {
        let stored = appSwitch.isOn
        guard stored != isOn else { return }
        isOn = stored
        if stored { started = false }
    }

    /// Applies a LOT-062 edit of `function`'s section locally, then writes it (LOT-131, LOT-132). Only while the switch is on,
    /// which governs every function (#1727); returns whether it changed the document. A failed write keeps the edit for the next sync.
    @discardableResult
    func edit(
        _ function: MPStorageFunction, _ change: @escaping @Sendable (inout MPStorageDocument, MPStorageStamp) throws -> Bool
    ) async -> Bool {
        guard isOn else { return false }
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

    /// The document for `function`'s reader (LOT-131, LOT-132): nil while the switch is off.
    func document(for function: MPStorageFunction) -> MPStorageDocument? {
        isOn ? document : nil
    }

    /// The stored read position of a group conversation (`MPListView.swift:354-373` @ 87fe0d1c), whenever MP storage is on
    /// (#1727); nil for a one-to-one conversation and for a flag without a page above 0 (legacy's link would hold `(null)`).
    func flag(for thread: PrivateMessageThread) -> MPStorageMPFlag? {
        guard isOn, thread.isGroup, let document, let post = thread.summary.topicID?.topic,
              let flag = MPStorageSync.flag(forThread: post, in: document), let page = flag.page, page > 0
        else { return nil }
        return flag
    }

    // The flag the reader moves goes to the device copy first (`moveFlag(of:to:)`, #858, #1727).
    /// Applies `change` to `function`'s section in the device copy only, nothing sent (the next sync sends it); false when it
    /// changed nothing, the switch is off, or the copy refused it (not read yet, too large).
    func editLocally(_ function: MPStorageFunction, _ change: @escaping MPStorageLocalEdit) async -> Bool {
        guard isOn, (try? await sync.edit(now: clock(), change)) == true else { return false }
        _ = await loadCopy()
        return true
    }

    // MARK: Internals

    /// Reads the forum copy and writes the local edits. The thread is gone, or this account has none: the creation question, as
    /// legacy on both paths (`MPStorage.m:88-91, 837-848`). A search that failed or hit its limit throws, and asks nothing.
    private func syncOnce() async throws(MPStorageSyncError) {
        threadMissing = try await sync.sync(now: clock()) == .noThread
        if threadMissing { asksCreation = true }
    }

    private func turn(_ enabled: Bool) {
        appSwitch.set(enabled)
        isOn = enabled
    }

    /// The forum's storage message is not a readable document: the storage goes off with legacy's warning (`MPStorage.m:888-891`
    /// @ 87fe0d1c), so the app never keeps syncing against it. Nothing is deleted; switching on again reads it again.
    private func switchOffUnreadableStorage() {
        turn(false)
        warning = Self.unreadableWarning
    }

    /// Runs one call: `working` while it runs, then the copy is shown again and the status says how it went; `afterSync`
    /// follows a success that found the thread, unless `merges` (read once the call is done) says the call read nothing.
    /// `switchingOn`: the call is the member's switch-on, so an unreadable storage message leaves it off, with the warning.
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
