import Foundation
import HFRStorage
import Security

// New in SwiftHFR (#1898, ADR 0013 Amendment 9): legacy keeps no delete link (no `delete_url` in the tree @ 87fe0d1c), so after an
// upgrade the state legacy has is « none kept ».
/// The one-time removal, at launch, of the delete links the retired uploader v2 (#1754, ADR 0013 Amendment 8) kept in the iCloud
/// Keychain: one call deletes every item of the links' own service, synchronizable or not, without reading a value. It never
/// reaches the account copy of LOT-173 (that service is the bundle identifier alone) and deletes no image on the host.
enum RetiredDeleteLinksPurge {
    /// The flag a finished purge leaves in the device's settings: the purge does not run again.
    static let doneKey = "rehost_delete_links_purged"

    /// The links' service: the bundle identifier and `.rehost.delete` (ADR 0013 Amendment 8).
    static func service(bundleIdentifier: String) -> String { bundleIdentifier + ".rehost.delete" }

    /// The query of every link item: generic passwords of `service`, synchronizable or device-only (`kSecAttrSynchronizableAny`:
    /// without it a query matches device-only items alone).
    static func query(service: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecUseDataProtectionKeychain as String: true
        ]
    }

    /// Runs the purge once: deletes the items, then records `doneKey`. Nothing found is a success. Any other Keychain status (the
    /// device not yet unlocked since boot, for one) records nothing, so the next launch tries again; nothing throws.
    /// Returns whether the purge ran to its end this time.
    @discardableResult
    static func run(
        store: any SettingsStore,
        service: String = service(bundleIdentifier: Bundle.main.bundleIdentifier ?? "SwiftHFR"),
        delete: ([String: Any]) -> OSStatus = { SecItemDelete($0 as CFDictionary) }
    ) -> Bool {
        guard store.rawValue(forKey: doneKey) == nil else { return false }
        let status = delete(query(service: service))
        guard status == errSecSuccess || status == errSecItemNotFound else { return false }
        store.setRawValue(.bool(true), forKey: doneKey)
        return true
    }
}
