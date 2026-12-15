import Foundation
import Security

// New in SwiftHFR (#1903, ADR 0013 Amendment 10): legacy keeps its accounts on the device only (no synchronizable item in the tree
// @ 87fe0d1c, `AppSettingsView.swift:374-596` has no account sync), so after an upgrade the state legacy has is « no copy ».
/// The removal, at every launch, of the two items the retired iCloud Keychain account sync (LOT-173) wrote: the synchronizable
/// copy of the accounts and this device's sync state. Each is deleted by its own account name, without reading a value; the
/// device-only account store shares their service (the bundle identifier) and is never matched (`hfr.accounts.v1`). Every launch,
/// not once: a copy an older build writes again is gone the next time any updated device starts (operator, #1921).
enum RetiredAccountSyncPurge {
    /// The account names of the retired items: the synchronizable copy, then the device-only state.
    static let accountNames = ["hfr.accounts.sync.v1", "hfr.accounts.sync-state.v1"]

    /// The query of one retired item: a generic password of `service` and `account`, synchronizable or device-only
    /// (`kSecAttrSynchronizableAny`: without it a query matches device-only items alone), in the data-protection Keychain,
    /// with no access group (the app's default, where the sync wrote them).
    static func query(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecUseDataProtectionKeychain as String: true
        ]
    }

    /// Deletes both items. Every status is ignored (nothing found, the device not yet unlocked since boot): the next launch
    /// tries again, and nothing throws.
    static func run(
        service: String = LiveCredentials.service,
        delete: ([String: Any]) -> OSStatus = { SecItemDelete($0 as CFDictionary) }
    ) {
        for account in accountNames {
            _ = delete(query(service: service, account: account))
        }
    }

    /// `run()` off the main thread, at utility priority, so the launch never waits on the Keychain.
    static func runInBackground() {
        Task.detached(priority: .utility) { run() }
    }
}
