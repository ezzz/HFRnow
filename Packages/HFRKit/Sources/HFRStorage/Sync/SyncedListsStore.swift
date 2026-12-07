import Foundation
import HFRModels

/// Copies the allowlist, the super-favourites, the app smiley favourites and the reading positions to the iCloud
/// key-value store and back (LOT-172 part 2, ADR 0013 §3 and Amendment 2), and the newest uploads of the rehost history
/// (#966, Amendment 4). The local stores stay the masters on the device; each list is one cloud key holding the whole
/// list (`SyncedListEnvelope`), last writer wins on the whole list, the reading positions are merged per topic, newest
/// first, and the upload history is merged by id with its removals (`RehostHistoryEnvelope`).
///
/// Every event (a cloud change, a saved local change, the account list, a timer) is handled one at a time by `run()`,
/// so a push never interleaves with an apply. Apple ID rules (Amendment 2): nothing is applied or pushed while no Apple ID
/// is signed in, and the lists stay; when a different Apple ID signs in, the lists of the previous one are set aside on
/// the device (`SyncedListsDeviceState`), never uploaded under the new one, and come back if it signs in again within
/// `SyncedSettingsStore.quarantineLifetime`.
public actor SyncedListsStore {
    /// The number of reading positions per account kept in the cloud (the most recently updated).
    public static let positionsLimit = 200
    /// Apple's limit on the length of a key, in UTF-8 bytes.
    public static let maximumKeyLength = 64
    /// The number of rehost uploads kept in the cloud (the newest); the whole history stays on the device.
    public static let rehostHistoryLimit = 100
    /// The cloud key of the allowlist.
    static let allowlistKey = "allowlist"
    /// The cloud key of the rehost upload history (#966): one key for the device, like the history itself.
    static let rehostHistoryKey = "rehosthistory"

    enum Event: Sendable {
        case cloud(SyncedStoreChange)
        case listsChanged
        case positionsChanged
        case positionsDue(Int)
        case flushPositions
        case accountsChanged
        case graceEnded
    }

    /// The local stores, by the prefix of their cloud keys.
    enum Slot: String, CaseIterable {
        case allowlist
        case superFavorites = "superfavorites"
        case smileyFavorites = "smileyfavorites"
        case positions
        case rehostHistory = "rehosthistory"

        /// Whether the store holds one list for the device (its cloud key is its raw value), not one per account.
        var isGlobal: Bool { self == .allowlist || self == .rehostHistory }

        /// Whether `key` is the cloud key of one of this store's lists.
        func owns(_ key: String) -> Bool {
            isGlobal ? key == rawValue : key.hasPrefix("\(rawValue).")
        }
    }

    let cloud: any SyncedKeyValueStore
    let pseudoLists: PseudoListStore
    let superFavorites: SuperFavoritesStore
    let smileyFavorites: AppSmileyFavoritesStore
    let positions: ReadingPositionStore
    let rehostHistory: RehostUploadHistoryStore?
    let accounts: @Sendable () async -> [String]
    let clock: @Sendable () -> Date
    let sleep: @Sendable (Duration) async -> Void
    let positionsDelay: Duration
    let launchGrace: Duration
    let events: AsyncStream<Event>
    let sink: AsyncStream<Event>.Continuation

    var device: SmallStoreState<SyncedListsDeviceState>
    var deviceStateLoaded = false
    var owner: String?
    var stale: [String: String] = [:]
    var unsaved: [String: SyncQuarantineEntry] = [:]
    /// Per cloud key, the digest of the list last synced (`SyncedListsDeviceState.synced`).
    var synced: [String: String] = [:]
    /// Accounts erased here whose cloud keys wait for their Apple ID, by the Apple ID's identity (`SyncedListsDeviceState.erasures`).
    var erasures: [String: [String]] = [:]
    /// How many account erases are running; the events that come meanwhile are replaced by one reconcile when they end.
    var erasing = 0
    var eraseDeferred = false
    /// Whether the device file lags behind the owner, the stale stores or the digests: the sync then pauses, since
    /// the next launch would read an older owner.
    var stateUnsaved = false
    /// Whether the restore of a switch could not run when it was due (an owner change not yet saved).
    var restoreDeferred = false
    /// Stores that stopped being stale while the owner's restore could not run: only their lists come back.
    var restoreDeferredSlots: Set<Slot> = []
    /// Whether `run()` finished the launch and forwards the stores' changes (tests wait for it).
    var isRunning = false
    var positionsTimer: Task<Void, Never>?
    var positionsPending = false
    var positionsGeneration = 0
    var waitingForStore = false

    /// The cloud keys the store refused for quota; their local lists are kept.
    public internal(set) var quotaViolations: Set<String> = []
    /// Accounts whose cloud keys would exceed `maximumKeyLength`: their lists stay on the device.
    public internal(set) var unsyncedAccounts: Set<String> = []
    /// Whether the last look found no Apple ID (a nil identity token). Nothing syncs then; the app can log it, since the
    /// token is the iCloud Drive identity and has not been checked against the key-value store on a device (#1596).
    /// With an unreadable device file the sync stops at launch and the flag is set only there.
    public internal(set) var noAppleIDSeen = false
    /// Why the device state file could not be read or written, or nil. Unreadable, it stops the sync: the owner of the
    /// local lists is unknown, so nothing may be pushed.
    public internal(set) var deviceStateFailure: SmallStoreError?

    /// Creates the sync over the cloud store, the local stores, the app's accounts (`md_user` as the app stores it) and
    /// the device-only state file. `rehostHistory` nil: the upload history stays on the device. Nothing happens until
    /// `run()`.
    public init(
        cloud: any SyncedKeyValueStore,
        pseudoLists: PseudoListStore,
        superFavorites: SuperFavoritesStore,
        smileyFavorites: AppSmileyFavoritesStore,
        positions: ReadingPositionStore,
        rehostHistory: RehostUploadHistoryStore? = nil,
        deviceState: any SmallStorePersistence<SyncedListsDeviceState>,
        accounts: @escaping @Sendable () async -> [String],
        clock: @escaping @Sendable () -> Date = { Date() },
        positionsDelay: Duration = .seconds(30),
        launchGrace: Duration = .seconds(5),
        sleep: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.cloud = cloud
        self.pseudoLists = pseudoLists
        self.superFavorites = superFavorites
        self.smileyFavorites = smileyFavorites
        self.positions = positions
        self.rehostHistory = rehostHistory
        self.accounts = accounts
        self.clock = clock
        self.positionsDelay = positionsDelay
        self.launchGrace = launchGrace
        self.sleep = sleep
        device = SmallStoreState(persistence: deviceState)
        (events, sink) = AsyncStream.makeStream(of: Event.self)
    }

    // MARK: Running

    /// Handles an Apple ID change made while the app was not running, then every event until the task is cancelled.
    /// Call it once.
    public func run() async {
        // Listening first: a change saved while the launch runs is not missed.
        let cloudChanges = cloud.changes()
        let allowlistChanges = await pseudoLists.allowlistChanges()
        let superFavoriteChanges = await superFavorites.changes()
        let smileyFavoriteChanges = await smileyFavorites.changes()
        let positionChanges = await positions.changes()
        let rehostChanges = await rehostHistory?.changes()
        await start()
        await withTaskGroup(of: Void.self) { group in
            let sink = sink
            group.addTask { for await change in cloudChanges { sink.yield(.cloud(change)) } }
            group.addTask { for await _ in allowlistChanges { sink.yield(.listsChanged) } }
            group.addTask { for await _ in superFavoriteChanges { sink.yield(.listsChanged) } }
            group.addTask { for await _ in smileyFavoriteChanges { sink.yield(.listsChanged) } }
            group.addTask { for await _ in positionChanges { sink.yield(.positionsChanged) } }
            if let rehostChanges {
                group.addTask { for await _ in rehostChanges { sink.yield(.listsChanged) } }
            }
            isRunning = true
            for await event in events {
                await handle(event)
            }
            positionsTimer?.cancel()
            group.cancelAll()
        }
    }

    /// Queues the push of a pending reading-position change, handled before any later event; the app calls it when it
    /// goes to the background (the system uploads from its own queue afterwards).
    nonisolated public func flushPositions() {
        sink.yield(.flushPositions)
    }

    /// Tells the sync the app's accounts changed: an added account gets the initial-sync rule.
    nonisolated public func accountsDidChange() {
        sink.yield(.accountsChanged)
    }

    /// The launch: the device file is read, an Apple ID change made meanwhile is handled, then the initial-sync rule.
    func start() async {
        _ = appleIDSeen()
        guard let document = device.document() else {
            deviceStateFailure = device.failure()
            return
        }
        deviceStateLoaded = true
        owner = document.owner
        stale = document.stale
        synced = document.synced
        erasures = document.erasures
        purge()
        await settleStaleStores()
        guard let current = appleIDSeen() else { return }
        guard let owner else {
            // No owner yet: the lists made without an Apple ID seed this one (ADR 0013 §5 step 2).
            setOwner(current)
            await reconcile()
            return
        }
        if cloud.isCurrentAccount(owner) {
            await reconcile()
            return
        }
        await switchOwner(from: owner, to: current)
        // The token can name the new Apple ID before the system replaced the store's content: wait for the store.
        waitingForStore = true
        schedule(.graceEnded, after: launchGrace)
    }

    /// Handles one event (see the type's rules).
    func handle(_ event: Event) async {
        guard deviceStateLoaded else { return }
        // An account erase is half way (its local lists are not emptied yet): a push now would give its lists back to the cloud.
        guard erasing == 0 else {
            eraseDeferred = true
            return
        }
        // A refusal is marked before the recovery of a paused sync: its reconcile must not take the older cloud list
        // the store kept for the latest one and replace the local list with it.
        if case .cloud(let change) = event, change.reason == .quotaViolation { refused(change.keys) }
        await catchUp()
        settlePendingErasures()
        switch event {
        case .cloud(let change):
            await handle(change)
        case .listsChanged:
            await pushLists()
        case .positionsChanged:
            positionsPending = true
            positionsGeneration += 1
            positionsTimer?.cancel()
            positionsTimer = schedule(.positionsDue(positionsGeneration), after: positionsDelay)
        case .positionsDue(let generation):
            if generation == positionsGeneration { await pushPendingPositions() }
        case .flushPositions:
            // Unconditional: a change saved during the launch can still sit in its store's stream. A push happens
            // only when the places differ from the cloud's.
            positionsGeneration += 1
            positionsTimer?.cancel()
            await pushAllPositions()
        case .accountsChanged:
            await reconcile()
        case .graceEnded:
            await endGrace()
        }
    }

    /// Before each event: a paused device file saved again (the sync then resumes with the initial-sync rule for every
    /// list and every account's positions, as after a switch), then the stale stores.
    private func catchUp() async {
        let wasPaused = stateUnsaved
        if stateUnsaved { saveDeviceState() }
        await settleStaleStores()
        if wasPaused, !stateUnsaved { await reconcile() }
    }

    private func pushPendingPositions() async {
        guard positionsPending else { return }
        await pushAllPositions()
    }

    private func endGrace() async {
        guard waitingForStore else { return }
        waitingForStore = false
        await reconcile()
    }

    func handle(_ change: SyncedStoreChange) async {
        let wasWaiting = waitingForStore
        waitingForStore = false
        if change.reason != .accountChange, cloud.accountIdentity() != nil,
           owner.map({ !cloud.isCurrentAccount($0) }) ?? true {
            // An Apple ID change whose notification was missed.
            await accountChanged()
            return
        }
        switch change.reason {
        case .accountChange:
            await accountChanged()
        case .initialSync:
            await reconcile()
        case .quotaViolation:
            // Marked by `handle(_ event:)` before any recovery: marking again here would undo the recovery's push.
            if wasWaiting { await reconcile() }
        case .serverChange:
            if wasWaiting {
                await reconcile()
            } else {
                for key in change.keys where Self.isListKey(key) { await apply(key) }
            }
        }
    }

    /// Lists the cloud refused for quota: reported, and no longer taken as synced, so the cloud's older list never
    /// replaces them and the next change or initial sync pushes them again. A paused sync saves the mark when it
    /// resumes (`catchUp()`): saving it here would skip the recovery's initial-sync rule.
    private func refused(_ keys: [String]) {
        let lists = keys.filter(Self.isListKey)
        quotaViolations.formUnion(lists)
        for key in lists where Self.usesDigest(key) { synced[key] = Self.refusedDigest }
        if !stateUnsaved { saveDeviceState() }
    }

    // MARK: Apple ID

    /// Whether lists may be applied and pushed: an Apple ID signed in that owns the local lists, its store content
    /// trusted, a format this build reads.
    var isActive: Bool {
        guard deviceStateLoaded, !stateUnsaved, !waitingForStore, ownerIsSignedIn else { return false }
        return cloudSchemaIsReadable
    }

    /// Whether the store holds the owner's Apple ID now. Checked again after each suspension of an apply or a push:
    /// the system can switch the Apple ID before its notification is handled.
    var ownerIsSignedIn: Bool {
        guard let owner, cloud.accountIdentity() != nil else { return false }
        return cloud.isCurrentAccount(owner)
    }

    /// The current identity token, recording whether there is one (`noAppleIDSeen`).
    private func appleIDSeen() -> String? {
        let identity = cloud.accountIdentity()
        noAppleIDSeen = identity == nil
        return identity
    }

    func accountChanged() async {
        // Signed out: the lists stay and nothing is pushed until an Apple ID signs in (Amendment 2).
        guard let current = appleIDSeen() else { return }
        if let owner, !cloud.isCurrentAccount(owner) {
            await switchOwner(from: owner, to: current)
        } else if owner == nil {
            setOwner(current)
        }
        await reconcile()
    }

    /// Sets the previous Apple ID's lists aside, makes the new one the owner, then brings back its lists, once the
    /// device file names it: restored lists must never be set aside under the previous Apple ID at the next launch.
    func switchOwner(from previous: String, to current: String) async {
        await setAside(owner: previous)
        synced = [:]
        setOwner(current)
        guard !stateUnsaved else {
            restoreDeferred = true
            return
        }
        await restore(for: current)
    }

    func setOwner(_ identity: String) {
        owner = identity
        saveDeviceState()
    }
}
