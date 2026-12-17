import Foundation
import Security

// New in SwiftHFR (#1898, ADR 0013 Amendment 9): legacy keeps no delete link (no `delete_url` in the tree @ 87fe0d1c), so after an
// upgrade the state legacy has is « none kept ».
/// The removal, at every launch, of the delete links the retired uploader v2 (#1754, ADR 0013 Amendment 8) kept in the iCloud
/// Keychain: one call deletes every item of the links' own service, synchronizable or not, without reading a value. It never
/// reaches the accounts (their service is the bundle identifier alone) and deletes no image on the host. Every launch, not once
/// (#1909, as the account sync's purge since #1921): a link an older build writes again is gone the next time any updated device
/// starts. The done flag earlier builds stored after a first purge is no longer read (ADR 0013 Amendment 9).
enum RetiredDeleteLinksPurge {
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

    /// Deletes the items. Every status is ignored (nothing found, the device not yet unlocked since boot): the next launch tries
    /// again, and nothing throws.
    static func run(
        service: String = service(bundleIdentifier: Bundle.main.bundleIdentifier ?? "SwiftHFR"),
        delete: ([String: Any]) -> OSStatus = { SecItemDelete($0 as CFDictionary) }
    ) {
        _ = delete(query(service: service))
    }

    /// `run()` off the main thread, at utility priority, so the launch never waits on the Keychain.
    static func runInBackground() {
        Task.detached(priority: .utility) { run() }
    }
}
