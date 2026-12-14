import Foundation
import HFRStorage
import Security
@testable import SwiftHFR
import Testing

/// #1898 (ADR 0013 Amendment 9): the delete links of the retired uploader v2 leave the iCloud Keychain once, at launch.
struct RetiredDeleteLinksPurgeTests {
    private let service = "com.example.app.rehost.delete"

    @Test func theServiceIsTheLinksOwnNeverTheAccountCopys() {
        #expect(RetiredDeleteLinksPurge.service(bundleIdentifier: "com.example.app") == service)
        #expect(RetiredDeleteLinksPurge.service(bundleIdentifier: "com.example.app") != "com.example.app")
    }

    /// One delete of every generic password of the links' service, synchronizable or not, that reads no value.
    @Test func theQueryDeletesEveryLinkSynchronizableOrNot() {
        let query = RetiredDeleteLinksPurge.query(service: service)
        #expect(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(query[kSecAttrService as String] as? String == service)
        #expect(query[kSecAttrSynchronizable as String] as? String == kSecAttrSynchronizableAny as String)
        #expect(query[kSecAttrAccount as String] == nil, "every item of the service, orphans included")
        #expect(query[kSecReturnData as String] == nil && query[kSecMatchLimit as String] == nil, "no value is read")
    }

    @Test(arguments: [errSecSuccess, errSecItemNotFound])
    func aFinishedPurgeIsRecordedAndNeverRunsAgain(status: OSStatus) {
        let store = InMemorySettingsStore()
        var queries: [[String: Any]] = []
        #expect(RetiredDeleteLinksPurge.run(store: store, service: service) { queries.append($0); return status })
        #expect(queries.count == 1)
        #expect(queries.first?[kSecAttrService as String] as? String == service)
        #expect(store.rawValue(forKey: RetiredDeleteLinksPurge.doneKey) == .bool(true))
        #expect(!RetiredDeleteLinksPurge.run(store: store, service: service) { queries.append($0); return status })
        #expect(queries.count == 1, "the second launch does not touch the Keychain")
    }

    /// A refused call (the device not yet unlocked since boot) records nothing and does not crash: the next launch tries again.
    @Test func aRefusedPurgeIsTriedAgainAtTheNextLaunch() {
        let store = InMemorySettingsStore()
        #expect(!RetiredDeleteLinksPurge.run(store: store, service: service) { _ in errSecInteractionNotAllowed })
        #expect(store.rawValue(forKey: RetiredDeleteLinksPurge.doneKey) == nil)
        var calls = 0
        #expect(RetiredDeleteLinksPurge.run(store: store, service: service) { _ in calls += 1; return errSecSuccess })
        #expect(calls == 1)
    }
}
