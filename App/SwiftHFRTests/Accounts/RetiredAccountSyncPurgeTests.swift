import Foundation
import HFRStorage
import Security
@testable import SwiftHFR
import Testing

/// #1903 (ADR 0013 Amendment 10): the two items of the retired iCloud Keychain account sync leave the Keychain once, at launch;
/// the device-only accounts, under the same service, stay.
struct RetiredAccountSyncPurgeTests {
    private let service = "com.example.app"

    @Test func theItemsAreTheSyncsOwnNeverTheAccountStore() {
        #expect(RetiredAccountSyncPurge.accountNames == ["hfr.accounts.sync.v1", "hfr.accounts.sync-state.v1"])
        #expect(!RetiredAccountSyncPurge.accountNames.contains(KeychainCredentialStore.defaultAccountName))
    }

    /// One delete per item, named by its account, synchronizable or not, that reads no value.
    @Test(arguments: RetiredAccountSyncPurge.accountNames)
    func theQueryDeletesOneItemSynchronizableOrNot(account: String) {
        let query = RetiredAccountSyncPurge.query(service: service, account: account)
        #expect(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(query[kSecAttrService as String] as? String == service)
        #expect(query[kSecAttrAccount as String] as? String == account, "never every item of the service: the accounts share it")
        #expect(query[kSecAttrSynchronizable as String] as? String == kSecAttrSynchronizableAny as String)
        #expect(query[kSecReturnData as String] == nil && query[kSecMatchLimit as String] == nil, "no value is read")
    }

    @Test(arguments: [errSecSuccess, errSecItemNotFound])
    func aFinishedPurgeIsRecordedAndNeverRunsAgain(status: OSStatus) {
        let store = InMemorySettingsStore()
        var accounts: [String] = []
        let delete = { (query: [String: Any]) -> OSStatus in
            accounts.append(query[kSecAttrAccount as String] as? String ?? "")
            return status
        }
        #expect(RetiredAccountSyncPurge.run(store: store, service: service, delete: delete))
        #expect(accounts == RetiredAccountSyncPurge.accountNames)
        #expect(store.rawValue(forKey: RetiredAccountSyncPurge.doneKey) == .bool(true))
        #expect(!RetiredAccountSyncPurge.run(store: store, service: service, delete: delete))
        #expect(accounts.count == 2, "the second launch does not touch the Keychain")
    }

    /// A refused call (the device not yet unlocked since boot) records nothing and does not crash: the next launch tries again.
    @Test func aRefusedPurgeIsTriedAgainAtTheNextLaunch() {
        let store = InMemorySettingsStore()
        #expect(!RetiredAccountSyncPurge.run(store: store, service: service) { query in
            query[kSecAttrAccount as String] as? String == "hfr.accounts.sync.v1" ? errSecSuccess : errSecInteractionNotAllowed
        })
        #expect(store.rawValue(forKey: RetiredAccountSyncPurge.doneKey) == nil)
        var calls = 0
        #expect(RetiredAccountSyncPurge.run(store: store, service: service) { _ in calls += 1; return errSecSuccess })
        #expect(calls == 2)
    }
}
