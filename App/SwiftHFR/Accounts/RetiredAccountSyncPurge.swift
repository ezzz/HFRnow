import Foundation
import HFRStorage
import Security

// New in SwiftHFR (#1903, ADR 0013 Amendment 10): legacy keeps its accounts on the device only (no synchronizable item in the tree
// @ 87fe0d1c, `AppSettingsView.swift:374-596` has no account sync), so after an upgrade the state legacy has is « no copy ».
/// The one-time removal, at launch, of the two items the retired iCloud Keychain account sync (LOT-173) wrote: the synchronizable
/// copy of the accounts and this device's sync state. Each is deleted by its own account name, without reading a value; the
/// device-only account store shares their service (the bundle identifier) and is never matched (`hfr.accounts.v1`).
enum RetiredAccountSyncPurge {
    /// The flag a finished purge leaves in the device's settings: the purge does not run again.
    static let doneKey = "account_sync_purged"

    /// The account names of the retired items: the synchronizable copy, then the device-only state.
    static let accountNames = ["hfr.accounts.sync.v1", "hfr.accounts.sync-state.v1"]

    /// The query of one retired item: a generic password of `service` and `account`, synchronizable or device-only
    /// (`kSecAttrSynchronizableAny`: without it a query matches device-only items alone).
    static func query(service: String, account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecUseDataProtectionKeychain as String: true
        ]
    }

    /// Runs the purge once: deletes both items, then records `doneKey`. Nothing found is a success. Any other Keychain status (the
    /// device not yet unlocked since boot, for one) records nothing, so the next launch tries again; nothing throws.
    /// Returns whether the purge ran to its end this time.
    @discardableResult
    static func run(
        store: any SettingsStore,
        service: String = Bundle.main.bundleIdentifier ?? "hfrplus.red.super",
        delete: ([String: Any]) -> OSStatus = { SecItemDelete($0 as CFDictionary) }
    ) -> Bool {
        guard store.rawValue(forKey: doneKey) == nil else { return false }
        let statuses = accountNames.map { delete(query(service: service, account: $0)) }
        guard statuses.allSatisfy({ $0 == errSecSuccess || $0 == errSecItemNotFound }) else { return false }
        store.setRawValue(.bool(true), forKey: doneKey)
        return true
    }
}
