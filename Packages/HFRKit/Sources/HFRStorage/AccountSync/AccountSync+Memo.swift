import Foundation
import HFRModels
import Synchronization

/// What the account sync keeps in memory, so a launch, a foreground and a valid session check read the Keychain less (#1499).
extension AccountSync {
    /// The device state as last read or written (its item is device-only: no other writer), the state an off reconcile
    /// found nothing to act on, and the login cookies each refresh was last stamped for.
    /// Kept in the process only: the first refresh after each launch stamps and writes the state once.
    struct Memo: Sendable {
        var state: AccountSyncState?
        var idleOff: AccountSyncState?
        var logins: [String: [String: [String]]] = [:]
    }

    /// Whether a reconcile is a confirming read, and the account a refresh just confirmed against the forum (#1416).
    struct Confirmation {
        var isRead: Bool
        var key: String?
    }

    /// Remembers that an off device with accounts of its own, that honoured no tombstone, has nothing to act on: none of the
    /// off rules (race repair, bootstrap, a tombstone met with no account) applies to it, whatever the copy holds. A change
    /// of the state or of the accounts (`localChange`) makes it read the copy again.
    func noteIdleWhileOff(_ state: AccountSyncState) {
        guard !state.isOn, state.hadLocalAccounts, state.honouredDeletedAt == nil,
              (try? accounts.load().accounts.isEmpty) == false else { return }
        memo.withLock { $0.idleOff = state }
    }

    /// Whether a refresh of an account whose login cookies are those it was last stamped for needs no new stamp: only the
    /// cookies' dates or the token changed, and new credentials are what a stamp dates (#1390).
    func stampIsCurrent(for change: AccountSyncChange, in state: AccountSyncState) -> Bool {
        guard case .refresh(let pseudo) = change else { return false }
        let key = AccountKey.make(pseudo)
        guard state.stamps[key] != nil, let login = loginCookies(of: pseudo) else { return false }
        return memo.withLock { $0.logins[key] } == login
    }

    /// Keeps the login cookies an account was just stamped for (none for a removed one).
    func noteLogin(of change: AccountSyncChange) {
        switch change {
        case .login(let pseudo), .refresh(let pseudo):
            let key = AccountKey.make(pseudo)
            let login = loginCookies(of: pseudo)
            memo.withLock { $0.logins[key] = login }
        case .removal(let pseudo):
            memo.withLock { $0.logins[AccountKey.make(pseudo)] = nil }
        }
    }

    func loginCookies(of pseudo: String) -> [String: [String]]? {
        (try? accounts.load().account(matching: pseudo)).map(AccountSyncMerge.loginIdentity(of:))
    }
}
