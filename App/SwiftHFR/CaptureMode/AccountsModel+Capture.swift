#if DEBUG
import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage

extension AccountsModel {
    /// The model of the capture mode (#1826): one account, `user1`, signed in by simulation: no cookie, no `hash_check`, no password,
    /// in memory only (the Keychain is never read nor written). Logins are refused (`OfflineLogin`) and no session check sends anything.
    static func capture() -> AccountsModel {
        let store = InMemoryCredentialStore()
        // A failed save leaves the capture logged out, which a capture shows at once: no reason to stop the launch.
        _ = try? store.save(Account(pseudo: CaptureMode.accountName, isMain: true), makeMain: true)
        return AccountsModel(store: store, loginService: OfflineLogin(), checker: CaptureSessionCheck(), avatars: NoAvatars())
    }
}

/// The simulated account is valid by definition; nothing is sent.
private struct CaptureSessionCheck: SessionChecking {
    func check(_ session: HFRSession) async -> SessionCheckResult { .valid }
}

extension AppLifecycle {
    /// The launch of the capture mode (#1826): the stored (simulated) account only. No legacy import, no iCloud reconcile, no
    /// notification prompt, no background check, no offline eviction, and no seasonal arrival, so the screens are the same at every
    /// capture.
    static func capture(accounts: AccountsModel) -> AppLifecycle {
        AppLifecycle(steps: Steps(
            importLegacy: {}, reconcileAccounts: {}, restoreAccounts: { await accounts.restore() },
            importForAccount: { _ in }, recheckSessions: {}, scheduleBackgroundCheck: {}, evictOffline: {},
            lockAndSeasons: { _ in }, askNotificationPermission: { _ in }
        ))
    }
}
#endif
