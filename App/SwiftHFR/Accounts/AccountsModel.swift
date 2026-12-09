import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage
import Observation
import UIKit

// The model owns the sessions, so the sync's take-over of the store (LOT-173, `adoptSyncReport`) lives next to them.
// swiftlint:disable file_length

// Port of HFRswift/Swift/AccountsStore.swift (AccountsStore) and HFRswift/Swift/AccountSessionService.swift (ObjCAccountSessionService)
// @ 2440d79. Differences: one HFRSession per account over the versioned credential store (LOT-065), typed errors, session check at
// launch and on foreground (GAP-160, GAP-165).
/// The accounts and their sessions: the single owner of `HFRSession`s in the app (LOT-081).
///
/// Mirrors the credential store (LOT-065): the account list is always what the store holds, and an account whose
/// store write failed is not shown. Each account has its own `HFRSession` (LOT-042), restored at launch from its stored
/// cookies and `hash_check`; the main account is the current one.
@MainActor
@Observable
final class AccountsModel {
    /// Accounts in store order.
    private(set) var rows: [AccountRow] = []
    /// A launch-time store problem, shown with its way out; nil when the store reads fine.
    private(set) var storeProblem: StoreProblem?
    /// True once `restore()` has read the store; until then the screens show no logged-out state.
    private(set) var hasRestored = false
    /// True while a restore (read and session checks) runs; a retry then waits for it instead of starting another.
    private(set) var isRestoring = false
    /// True while a quiet re-check (`recheckUnconfirmedSessions`) runs; no screen shows it.
    @ObservationIgnored private(set) var isRechecking = false
    /// Changes whenever `currentSession` becomes another object (select, remove, logout, a known current account
    /// added again). Screens built on the current session are rebuilt on it, never on `current?.id`, which does not
    /// change when the current account's session is replaced.
    private(set) var currentSessionGeneration = 0
    /// Changes whenever the current session changes in place: renewed by a re-login, given synced credentials, or found
    /// expired by a check. `currentSessionGeneration` does not move then, so the root is kept: its lists must ask again
    /// whether the account is signed in (#1195).
    private(set) var currentSessionChanges = 0

    @ObservationIgnored let store: any CredentialStore // internal for AccountsModel+Erase.swift (LOT-157)
    @ObservationIgnored private let loginService: any AccountLoggingIn
    @ObservationIgnored private let checker: any SessionChecking
    @ObservationIgnored private let avatars: any AvatarLoading
    /// The opt-in iCloud Keychain sync of the accounts (LOT-173); nil where it is not wanted (tests, previews).
    @ObservationIgnored let sync: AccountSync?
    /// Whether this device shares its accounts through iCloud Keychain (the settings switch).
    var isAccountSyncOn = false
    /// A one-time note about the sync (switched off from another device, an unreadable copy); nil when none.
    var accountSyncNotice: String?
    /// Whether this device's sync state is damaged, so the settings offer its reset (#1200 P3, option (b)).
    var isAccountSyncDamaged = false
    /// The session checks started for accounts another device replaced (tests await it).
    @ObservationIgnored private(set) var syncCheckTask: Task<Void, Never>?
    @ObservationIgnored private var sessions: [String: HFRSession] = [:]
    @ObservationIgnored private var statuses: [String: AccountSessionStatus] = [:]
    /// Advanced by every login saved for an account: a session write-back whose jar was read before it is stale,
    /// even when the login renewed the same `HFRSession` object.
    @ObservationIgnored private var loginSaves: [String: Int] = [:]
    /// Per account: the login (`loginIdentity`) its session held when a check or a login last confirmed it (#1276).
    @ObservationIgnored private var confirmedLogins: [String: Set<String>] = [:]
    /// The account whose write-back this device is pushing to the sync copy right now (`pushOwnRefresh`), if any.
    @ObservationIgnored private var pushingRefresh: String?
    /// How many reports of the account sync changed the store and were published (`adoptSyncReport`), so a caller knows the
    /// book it holds may be older than the store.
    @ObservationIgnored private var adoptedBySync = 0
    /// Bumped before an off-main reconcile (`fenceWriteBacks`).
    @ObservationIgnored private var writeBackFence = 0
    @ObservationIgnored private var restoreTask: Task<Void, Never>?
    @ObservationIgnored private var currentSessionID: ObjectIdentifier?
    /// When the last forum check of the sessions (launch or re-check) ended; nil until one has.
    @ObservationIgnored private var lastCheckEnd: Date?
    /// Cookie jar for browsing logged out; never holds an account's cookies.
    @ObservationIgnored private let loggedOutSession = HFRSession()
    /// Decoded avatars by account, so views never decode image bytes while rendering (LESSONS 49).
    @ObservationIgnored private var avatarImages: [String: (data: Data, image: UIImage)] = [:]
    /// The last avatar download started by a login (tests await it).
    @ObservationIgnored private(set) var avatarTask: Task<Void, Never>?
    /// Test seam: runs in `persistSession` after the jar is read and before the store is written.
    @ObservationIgnored var beforePersistWrite: (@MainActor () async -> Void)?

    /// Creates the model; nothing is read before `restore()`.
    init(
        store: any CredentialStore, loginService: any AccountLoggingIn, checker: any SessionChecking, avatars: any AvatarLoading,
        sync: AccountSync? = nil
    ) {
        self.store = store
        self.loginService = loginService
        self.checker = checker
        self.avatars = avatars
        self.sync = sync
    }

    /// The model the app runs with: Keychain store keyed by the bundle identifier, `LoginFlow`, the forum session check
    /// (LOT-044).
    static func live() -> AccountsModel {
        AccountsModel(
            // Shared with the legacy import (LOT-158): one instance, one lock.
            store: LiveCredentials.store,
            loginService: LoginFlow(),
            checker: ForumSessionCheck(),
            avatars: AnonymousAvatarLoader(),
            sync: LiveCredentials.sync
        )
    }

    /// The current (main) account.
    var current: AccountRow? { rows.first { $0.isMain } }

    /// The current account's session, for the screens that read the forum as that account; nil when logged out.
    var currentSession: HFRSession? { current.flatMap { sessions[$0.id] } }

    /// The session the forum screens use: the current account's, or one logged-out session kept for the whole run.
    var forumSession: HFRSession { currentSession ?? loggedOutSession }

    /// The session of an account.
    func session(for id: String) -> HFRSession? { sessions[id] }

    // MARK: - Launch

    /// Reads the store, rebuilds one session per account from its cookies and token, then checks each session.
    /// Runs once; later calls wait for the first one. `retryRestore()` reads again after a store problem.
    func restore() async {
        if let restoreTask { return await restoreTask.value }
        isRestoring = true
        let task = Task {
            await performRestore()
            isRestoring = false
        }
        restoreTask = task
        await task.value
    }

    /// Reads the store again (after the device was unlocked, for example). While a restore runs, waits for it
    /// instead: two restores at once would check every session twice.
    func retryRestore() async {
        if isRestoring, let restoreTask { return await restoreTask.value }
        restoreTask = nil
        await restore()
    }

    /// Erases every stored account; offered only for a corrupted store (LOT-065: never done silently).
    func eraseStoredAccounts() async {
        do {
            try store.removeAll()
        } catch {
            storeProblem = StoreProblem(error)
            return
        }
        await retryRestore()
    }

    private func performRestore() async {
        let book: AccountBook
        do {
            book = try store.load()
        } catch {
            storeProblem = StoreProblem(error)
            rows = []
            sessions = [:]
            noteCurrentSession()
            hasRestored = true
            return
        }
        storeProblem = nil
        var restored: [String: HFRSession] = [:]
        for account in book.accounts {
            restored[account.pseudo] = sessions[account.pseudo]
                ?? HFRSession(cookies: account.cookies, hashCheck: account.hashCheck)
        }
        sessions = restored
        statuses = statuses.filter { restored[$0.key] != nil }
        for account in book.accounts where statuses[account.pseudo] == nil {
            statuses[account.pseudo] = .checking
        }
        publish(book)
        hasRestored = true
        // A retry after a failed write: sessions already confirmed are written again, or their refreshed cookies
        // would stay unsaved until the next check.
        for account in book.accounts where statuses[account.pseudo] == .valid {
            await persistSession(of: account.pseudo)
        }
        await checkSessions(book.accounts.map(\.pseudo)) { $0 == .checking }
        lastCheckEnd = Date()
    }

    /// Shortest delay between the end of a check and a quiet re-check: the app coming back to the foreground several
    /// times a minute must not send a request each time.
    static let recheckInterval: TimeInterval = 5 * 60

    /// Checks again, quietly, the sessions the forum did not confirm (`restored` after an unknown page, `checkFailed`
    /// after a network error), when the app comes back to the foreground. Sessions already `valid` or `expired` are left
    /// alone; the rows keep their status until a result arrives, and a check that confirms nothing changes nothing.
    /// Skipped while another re-check or a restore runs (its own check may already have marked a session `checkFailed`
    /// and still be waiting on the next account), and until `recheckInterval` has passed since the last check.
    func recheckUnconfirmedSessions(now: Date = Date()) async {
        guard !isRechecking, !isRestoring else { return }
        if let lastCheckEnd, now.timeIntervalSince(lastCheckEnd) < Self.recheckInterval { return }
        let ids = rows.map(\.id).filter { Self.isUnconfirmed(statuses[$0]) }
        guard !ids.isEmpty else { return }
        isRechecking = true
        await checkSessions(ids, when: Self.isUnconfirmed)
        lastCheckEnd = Date()
        isRechecking = false
    }

    private static func isUnconfirmed(_ status: AccountSessionStatus?) -> Bool {
        switch status {
        case .restored, .checkFailed: true
        case .checking, .valid, .expired, nil: false
        }
    }

    /// Checks sessions one after the other, so the forum never sees a burst. Only accounts whose status passes
    /// `eligible` are checked, and a result is applied only if the account still has the same session and status: a
    /// login or a removal that landed during the check wins.
    private func checkSessions(_ ids: [String], when eligible: (AccountSessionStatus?) -> Bool) async {
        for id in ids {
            guard let session = sessions[id], eligible(statuses[id]) else { continue }
            let before = statuses[id]
            let saves = loginSaves[id, default: 0]
            let result = await checker.check(session)
            // Same session and status, and no login or adopted sync credentials meanwhile (the object stays the same then).
            guard sessions[id] === session, statuses[id] == before, loginSaves[id, default: 0] == saves else { continue }
            var published: AccountBook?
            switch result {
            case .valid:
                statuses[id] = .valid
                // The book the write-back returned is published as it is: no second read of the Keychain item (#1499).
                published = await persistSession(of: id)
            case .expired:
                statuses[id] = .expired
                if session === currentSession { currentSessionChanges += 1 }
            case .unconfirmed:
                statuses[id] = .restored
            case .failed(let error):
                statuses[id] = .checkFailed(error)
            }
            if let published { publish(published) } else { reloadRows() }
        }
    }

    // MARK: - Actions

    /// Logs in and stores the account. A new account becomes the current one (legacy `AccountSessionService.swift:68-75`);
    /// a known account logged in again keeps its place. On failure nothing changes, neither sessions nor store.
    func logIn(pseudo: String, password: String, for target: LoginTarget) async throws(AccountActionError) {
        let session: HFRSession
        let expectedUserKey: String?
        switch target {
        case .newAccount:
            // A fresh session: if the credentials are those of a known account, its session is replaced only
            // once the store has accepted the new cookies.
            session = HFRSession()
            expectedUserKey = nil
        case .existing(let id, _):
            guard let existing = sessions[id] else { throw .unknownAccount }
            session = existing
            expectedUserKey = id
        }
        let result: LoginResult
        do {
            result = try await loginService.logIn(
                pseudo: pseudo, password: password, into: session, expectedUserKey: expectedUserKey
            )
        } catch {
            throw .login(error)
        }
        let account = Account(
            pseudo: result.userKey, displayName: result.displayName,
            cookies: await session.cookies(), hashCheck: await session.hashCheck
        )
        // From here to the save there is no suspension point, so these checks still hold when the store is written.
        if case .existing(let id, _) = target {
            // Removed while the login ran (or while the jar was read above): saving now would bring the account back.
            guard sessions[id] === session else { throw .unknownAccount }
            // The login already renewed this session in memory; it stays valid even if the store write below fails.
            statuses[id] = .valid
            // The same object renewed: the root stays, and is told, whether or not the save below works (#1195).
            if session === currentSession { currentSessionChanges += 1 }
        }
        // A new account whose sheet was dismissed meanwhile is not added. A re-login is saved even then: its session
        // is already renewed in memory (LOT-043), and the store must hold what the session holds.
        if target == .newAccount, Task.isCancelled { throw .login(.network(.cancelled)) }
        let stored: Account
        do {
            stored = try store.save(account, makeMain: target == .newAccount)
        } catch {
            reloadRows()
            throw Self.actionError(error)
        }
        loginSaves[stored.pseudo, default: 0] += 1
        sessions[stored.pseudo] = session
        statuses[stored.pseudo] = .valid
        confirmedLogins[stored.pseudo] = Self.loginIdentity(of: account.cookies)
        storeProblem = nil
        reloadRows()
        noteSyncChange(.login(pseudo: stored.pseudo))
        if let avatarURL = result.avatarURL {
            avatarTask = Task { await self.fetchAvatar(at: avatarURL, for: stored.pseudo) }
        }
    }

    /// Makes an account the current one.
    func select(_ id: String) throws(AccountActionError) {
        do {
            guard try store.setMain(pseudo: id) else { throw AccountActionError.unknownAccount }
        } catch let error as AccountActionError {
            throw error
        } catch {
            throw Self.actionError(error)
        }
        reloadRows()
    }

    /// Removes an account from the app: its stored cookies and its session (no server logout, as legacy
    /// `MultisManager.m:125-153`). When it was the current one, the first remaining account becomes current.
    func remove(_ id: String) throws(AccountActionError) {
        let removed: Account
        do {
            guard let account = try store.deleteAccount(pseudo: id) else { throw AccountActionError.unknownAccount }
            removed = account
        } catch let error as AccountActionError {
            throw error
        } catch {
            throw Self.actionError(error)
        }
        sessions[id] = nil
        statuses[id] = nil
        confirmedLogins[id] = nil
        reloadRows()
        noteSyncChange(.removal(pseudo: removed.pseudo))
    }

    /// « Déconnexion » of the account menu: removes the current account from the app, as legacy's `deleteCurrent()` (#430,
    /// `Favorites.swift:898-904` @ 87fe0d1c; no server logout). Throws `unknownAccount` when there is none.
    func logOutCurrent() throws(AccountActionError) {
        guard let current else { throw .unknownAccount }
        try remove(current.id)
    }
}

// MARK: - Private

extension AccountsModel {
    /// Writes an account's current cookies and token back to the store, after the forum refreshed them. Skipped
    /// when the session lost its identity: a logged-out jar never replaces stored cookies. A failed write keeps the
    /// previous cookies and is reported as a store problem (LESSONS 8); the session in memory keeps working.
    ///
    /// Returns the stored book as the write-back left it, to publish without reading it again (#1499); nil when nothing was
    /// written back, or when the sync changed the store since (`adoptSyncReport` published that one).
    @discardableResult
    func persistSession(of id: String) async -> AccountBook? {
        guard let session = sessions[id] else { return nil }
        let saves = loginSaves[id, default: 0]
        let fence = writeBackFence
        guard await session.isLoggedIn() else { return nil }
        let cookies = await session.cookies()
        let hashCheck = await session.hashCheck
        if let beforePersistWrite { await beforePersistWrite() }
        // Replaced (a new login of the same pseudo) or removed while the jar was read: its cookies must not overwrite
        // what the store holds now. Nor if a login was saved meanwhile: a re-login renews this same session, so the
        // jar may have been read before it, and the store already holds the login. No suspension point follows.
        guard sessions[id] === session, loginSaves[id, default: 0] == saves, writeBackFence == fence else { return nil }
        // Written back only after a check or a login confirmed the session: a sync copy of this login is then not news.
        confirmedLogins[id] = Self.loginIdentity(of: cookies)
        do {
            let (refreshed, written) = try store.update { book -> (String?, AccountBook) in
                guard var account = book.account(matching: id) else { return (nil, book) }
                let before = account
                account.cookies = cookies
                account.hashCheck = hashCheck
                // `add` refreshes in place and refuses cookies whose `md_user` names another pseudo.
                let stored = try book.add(account, makeMain: false)
                return (stored == before ? nil : stored.pseudo, book)
            }
            // Only a real change is shared (LOT-173): a check that confirms the same cookies must not make this device's
            // copy look newer than a re-login on another device.
            guard let refreshed else { return written }
            let adoptions = adoptedBySync
            pushOwnRefresh(refreshed)
            return adoptedBySync == adoptions ? written : nil
        } catch CredentialStoreError.pseudoMismatch, CredentialStoreError.invalidPseudo {
            // The jar names another pseudo than the account: nothing is written and the store is intact, so this is
            // not a store problem. The screens must not keep using a jar of another identity: the session is rebuilt
            // from what is stored, and stays unconfirmed.
            restoreStoredSession(of: id)
        } catch {
            storeProblem = StoreProblem(error)
        }
        return nil
    }

    private func restoreStoredSession(of id: String) {
        do {
            guard let account = try store.load().account(matching: id) else { return }
            sessions[account.pseudo] = HFRSession(cookies: account.cookies, hashCheck: account.hashCheck)
            statuses[account.pseudo] = .restored
            reloadRows()
        } catch {
            storeProblem = StoreProblem(error)
        }
    }

    private func fetchAvatar(at url: URL, for id: String) async {
        // Decoded once here: bytes that are not an image are never stored.
        guard let data = await avatars.avatarData(at: url), let image = UIImage(data: data) else { return }
        avatarImages[id] = (data, image)
        do {
            let changed = try store.update { book -> String? in
                guard var account = book.account(matching: id), account.avatarData != data else { return nil }
                account.avatarData = data
                book.replace(account)
                return account.pseudo
            }
            if let changed { noteSyncChange(.refresh(pseudo: changed)) }
        } catch {
            // Avatar is decoration: the list keeps the placeholder.
            return
        }
        reloadRows()
    }

    /// Takes over what the account sync changed in the store (LOT-173): accounts another device removed lose their
    /// session; an added account gets a new session; an account whose cookies another device replaced keeps its session
    /// object, which adopts them like a re-login (so the screens built on it are not rebuilt); each is then checked like
    /// at launch. Before the first restore nothing is needed: the restore reads the store.
    func adoptSyncReport(_ report: AccountSyncReport) {
        guard hasRestored, !report.replaced.isEmpty || !report.dropped.isEmpty else { return }
        for id in report.dropped {
            sessions[id] = nil
            statuses[id] = nil
            confirmedLogins[id] = nil
        }
        let book: AccountBook
        do {
            book = try store.load()
        } catch {
            storeProblem = StoreProblem(error)
            return
        }
        let (installs, ids) = takeOver(report.replaced, from: book)
        adoptedBySync += 1
        publish(book)
        guard !ids.isEmpty else { return }
        syncCheckTask = Task {
            for install in installs {
                await install.session.adoptSyncedCredentials(cookies: install.account.cookies, hashCheck: install.account.hashCheck)
                if install.session === self.currentSession { self.currentSessionChanges += 1 }
            }
            await self.checkSessions(ids) { $0 == .checking }
        }
    }

    /// Makes every `persistSession` that already read its jar skip its write. A counter of its own: `loginSaves` also
    /// guards the results of checks, which a foreground reconcile must not discard.
    func fenceWriteBacks() {
        writeBackFence += 1
    }

    /// Installs the replaced accounts of `book`: a new session for an account this device had none for, the stored
    /// credentials for an existing one, each to be checked (`ids`). An existing session that a check or a login confirmed
    /// with the same login is left alone (#1276): HFR sends `md_user` and `md_passs` again with a new expiry on every
    /// logged-in answer, so every check's write-back is a refresh pushed to the copy, and a copy whose dates win the merge
    /// (another device's clock ahead) comes back as a replacement that differs only by those dates. Adopting it signalled a
    /// session change (the lists reload, #1231) and checked the session again, whose write-back came back again: the
    /// launch loop of #1276.
    private func takeOver(
        _ replaced: Set<String>, from book: AccountBook
    ) -> (installs: [(session: HFRSession, account: Account)], ids: [String]) {
        var installs: [(session: HFRSession, account: Account)] = []
        var ids: [String] = []
        for id in replaced {
            guard let account = book.account(matching: id) else { continue }
            if let session = sessions[account.pseudo] {
                if holdsConfirmedLogin(account) { continue }
                installs.append((session, account))
                // A write-back of the jar read before the adoption must not overwrite these cookies (as after a re-login).
                loginSaves[account.pseudo, default: 0] += 1
            } else {
                sessions[account.pseudo] = HFRSession(cookies: account.cookies, hashCheck: account.hashCheck)
            }
            statuses[account.pseudo] = .checking
            ids.append(account.pseudo)
        }
        return (installs, ids)
    }

    /// Whether the account's session is `valid` and needs nothing from a sync replacement (#1276): either the replacement
    /// is this device's own write-back coming back from the push (`pushOwnRefresh`), which then never starts another
    /// check of the account whatever the copy holds, so the loop is bounded; or it carries the login a check or a login
    /// confirmed.
    private func holdsConfirmedLogin(_ account: Account) -> Bool {
        guard statuses[account.pseudo] == .valid else { return false }
        return pushingRefresh == account.pseudo || confirmedLogins[account.pseudo] == Self.loginIdentity(of: account.cookies)
    }

    /// Pushes the write-back of a session a check or a login confirmed to the sync copy (LOT-173). A take-over that this
    /// push reports for the same account is its own refresh losing the merge to a copy dated ahead (#1276).
    private func pushOwnRefresh(_ pseudo: String) {
        pushingRefresh = pseudo
        noteSyncChange(.refresh(pseudo: pseudo))
        pushingRefresh = nil
    }

    /// The cookies that say which login a jar holds, without their dates (#1276): the values of `md_user` and `md_passs`,
    /// which stays the same across logins (HFR-PROTOCOL.md §6c, `R72`). `md_id` is left out: the login alone sets it, for
    /// 30 days (`W03`), so a jar drops it while a stored copy may still list it expired; it is implied by `md_user`.
    /// Compared in memory, never logged.
    static func loginIdentity(of cookies: [StoredCookie]) -> Set<String> {
        Set(cookies.filter { ["md_user", "md_passs"].contains($0.name) }.map { "\($0.name)=\($0.value)" })
    }

    private func reloadRows() {
        do {
            publish(try store.load())
        } catch {
            storeProblem = StoreProblem(error)
        }
    }

    private func publish(_ book: AccountBook) {
        let now = Date()
        rows = book.accounts.map { account in
            AccountRow(
                id: account.pseudo, displayName: account.displayName, isMain: account.isMain,
                avatar: avatar(for: account), status: statuses[account.pseudo] ?? .restored,
                sessionExpiry: AccountRow.sessionExpiry(in: account.cookies),
                lacksMemberID: !account.cookies.contains { $0.isLiveMemberID(at: now) }
            )
        }
        noteCurrentSession()
    }

    /// Bumps `currentSessionGeneration` when the current session is another object than last time.
    private func noteCurrentSession() {
        let identity = currentSession.map(ObjectIdentifier.init)
        guard identity != currentSessionID else { return }
        currentSessionID = identity
        currentSessionGeneration += 1
    }

    /// The decoded avatar of an account, decoding only bytes not seen before.
    private func avatar(for account: Account) -> UIImage? {
        guard let data = account.avatarData else {
            avatarImages[account.pseudo] = nil
            return nil
        }
        if let cached = avatarImages[account.pseudo], cached.data == data { return cached.image }
        guard let image = UIImage(data: data) else { return nil }
        avatarImages[account.pseudo] = (data, image)
        return image
    }

    private static func actionError(_ error: any Error) -> AccountActionError {
        (error as? CredentialStoreError).map(AccountActionError.store) ?? .storeFailed
    }
}

extension HFRSession {
    /// Installs the credentials another device stored for this account (LOT-173) in one actor turn, fenced like a login:
    /// a token read by a request that left before cannot overwrite them (#340).
    func adoptSyncedCredentials(cookies: [StoredCookie], hashCheck: String?) {
        replaceCookies(with: cookies + Self.memberIDToKeep(from: self.cookies(), adopting: cookies))
        updateHashCheck(hashCheck)
        advanceLoginGeneration()
    }

    /// The jar's `md_id` when a copy of the same member holds none live (#1420): only a login sets it (`W1420a`), HFR refuses
    /// profiles without it (`R1420c`), and a copy may lack it (another device's legacy import, or its login past 30 days).
    /// Legacy `5c0f10db` merges its account cookies the same way. A copy of another `md_user` takes the jar as it is.
    static func memberIDToKeep(from jar: [StoredCookie], adopting copy: [StoredCookie], now: Date = .now) -> [StoredCookie] {
        guard !copy.contains(where: { $0.isLiveMemberID(at: now) }) else { return [] }
        let user = { (cookies: [StoredCookie]) in cookies.first { $0.name == identityCookieName }?.value }
        guard let member = user(jar), member != loggedOutMarker, member == user(copy) else { return [] }
        return jar.filter { $0.isLiveMemberID(at: now) }
    }
}
