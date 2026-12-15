import Foundation
import HFRStorage
import Security
@testable import SwiftHFR
import Testing

/// #1903 (ADR 0013 Amendment 10): the two items of the retired iCloud Keychain account sync leave the Keychain at every launch;
/// the device-only accounts, under the same service, stay.
struct RetiredAccountSyncPurgeTests {
    private let service = "com.example.app"

    @Test func theItemsAreTheSyncsOwnNeverTheAccountStore() {
        #expect(RetiredAccountSyncPurge.accountNames == ["hfr.accounts.sync.v1", "hfr.accounts.sync-state.v1"])
        #expect(!RetiredAccountSyncPurge.accountNames.contains(KeychainCredentialStore.defaultAccountName))
    }

    /// The query is pinned: one item, named by its account, synchronizable or not, in the data-protection Keychain, with no
    /// access group, reading no value.
    @Test(arguments: RetiredAccountSyncPurge.accountNames)
    func theQueryIsPinned(account: String) {
        let query = RetiredAccountSyncPurge.query(service: service, account: account)
        #expect(Set(query.keys) == [
            kSecClass as String, kSecAttrService as String, kSecAttrAccount as String,
            kSecAttrSynchronizable as String, kSecUseDataProtectionKeychain as String
        ])
        #expect(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(query[kSecAttrService as String] as? String == service)
        #expect(query[kSecAttrAccount as String] as? String == account, "never every item of the service: the accounts share it")
        #expect(query[kSecAttrSynchronizable as String] as? String == kSecAttrSynchronizableAny as String)
        #expect(query[kSecUseDataProtectionKeychain as String] as? Bool == true)
        #expect(query[kSecAttrAccessGroup as String] == nil)
    }

    /// Every launch deletes both items again, whatever the last one found, and records nothing.
    @Test(arguments: [errSecSuccess, errSecItemNotFound, errSecInteractionNotAllowed])
    func everyLaunchDeletesBothItems(status: OSStatus) {
        var accounts: [String] = []
        let delete = { (query: [String: Any]) -> OSStatus in
            accounts.append(query[kSecAttrAccount as String] as? String ?? "")
            return status
        }
        RetiredAccountSyncPurge.run(service: service, delete: delete)
        RetiredAccountSyncPurge.run(service: service, delete: delete)
        #expect(accounts == RetiredAccountSyncPurge.accountNames + RetiredAccountSyncPurge.accountNames)
    }

    /// By default the purge queries the service of the live account store, the one the sync wrote under; never a fixed string.
    @Test func theDefaultServiceIsTheLiveAccountStores() {
        var services: [String?] = []
        RetiredAccountSyncPurge.run { query in
            services.append(query[kSecAttrService as String] as? String)
            return errSecItemNotFound
        }
        #expect(services == [LiveCredentials.store.service, LiveCredentials.store.service])
    }
}
