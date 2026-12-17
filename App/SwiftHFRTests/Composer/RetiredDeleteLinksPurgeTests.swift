import Foundation
import Security
@testable import SwiftHFR
import Testing

/// #1898, #1909 (ADR 0013 Amendment 9): the delete links of the retired uploader v2 leave the iCloud Keychain at every launch.
struct RetiredDeleteLinksPurgeTests {
    private let service = "com.example.app.rehost.delete"

    @Test func theServiceIsTheLinksOwnNeverTheAccountCopys() {
        #expect(RetiredDeleteLinksPurge.service(bundleIdentifier: "com.example.app") == service)
        #expect(RetiredDeleteLinksPurge.service(bundleIdentifier: "com.example.app") != "com.example.app")
    }

    /// The query is pinned: every generic password of the links' service, synchronizable or not, in the data-protection Keychain,
    /// with no account and no access group, reading no value.
    @Test func theQueryIsPinned() {
        let query = RetiredDeleteLinksPurge.query(service: service)
        #expect(Set(query.keys) == [
            kSecClass as String, kSecAttrService as String, kSecAttrSynchronizable as String,
            kSecUseDataProtectionKeychain as String
        ])
        #expect(query[kSecClass as String] as? String == kSecClassGenericPassword as String)
        #expect(query[kSecAttrService as String] as? String == service)
        #expect(query[kSecAttrSynchronizable as String] as? String == kSecAttrSynchronizableAny as String)
        #expect(query[kSecUseDataProtectionKeychain as String] as? Bool == true)
        #expect(query[kSecAttrAccount as String] == nil, "every item of the service, orphans included")
        #expect(query[kSecReturnData as String] == nil && query[kSecMatchLimit as String] == nil, "no value is read")
    }

    /// Every launch deletes again, whatever the last one found: nothing is recorded that would stop the next one.
    @Test(arguments: [errSecSuccess, errSecItemNotFound, errSecInteractionNotAllowed])
    func everyLaunchDeletesTheLinks(status: OSStatus) {
        var services: [String?] = []
        let delete = { (query: [String: Any]) -> OSStatus in
            services.append(query[kSecAttrService as String] as? String)
            return status
        }
        RetiredDeleteLinksPurge.run(service: service, delete: delete)
        RetiredDeleteLinksPurge.run(service: service, delete: delete)
        #expect(services == [service, service])
    }

    /// By default the purge queries the links' service under this app's bundle identifier; never a fixed string.
    @Test func theDefaultServiceIsThisAppsLinksService() {
        var services: [String?] = []
        RetiredDeleteLinksPurge.run { query in
            services.append(query[kSecAttrService as String] as? String)
            return errSecItemNotFound
        }
        #expect(services == [RetiredDeleteLinksPurge.service(bundleIdentifier: Bundle.main.bundleIdentifier ?? "SwiftHFR")])
    }
}
