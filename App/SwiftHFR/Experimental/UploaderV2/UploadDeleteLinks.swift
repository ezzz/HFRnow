import CryptoKit
import Foundation
import HFRModels
import Security
import Synchronization

// New in SwiftHFR (#1754, ADR 0013 Amendment 8): legacy never kept the host's `delete_url` (no `delete_url` in the tree @ 87fe0d1c).
/// Where the delete links of uploaded images are kept: one synchronizable Keychain item per upload, keyed by a hash of its
/// `RehostedImage.id` (ADR 0013 Amendment 8). The history never carries a link; nothing here logs one.
protocol UploadDeleteLinks: Sendable {
    /// Keeps `link` for the upload `id`, replacing any earlier one.
    func save(_ link: RehostDeleteLink, for id: String) throws
    /// The link kept for `id` when it is still a link on `host`; nil when there is none (or one this build cannot read).
    func link(for id: String, host: String) throws -> RehostDeleteLink?
    /// Deletes the link of `id` on every device of the iCloud Keychain; none is not an error.
    func remove(for id: String) throws
    /// Which of `ids` have a link, in one Keychain read.
    func ids(withLinks ids: [String]) throws -> Set<String>
    /// Deletes every link, orphans included, in one call that reads no value (the erase of ADR 0013 Amendment 8).
    func removeAll() throws
}

/// A Keychain failure, with its status only: never the link, never the query.
struct UploadDeleteLinkError: Error, Equatable {
    let status: OSStatus
}

/// The item's name and value (ADR 0013 Amendment 8): account `rehost.delete.v1.<sha256 hex of the id>`, value
/// `{"version":1,"deleteURL":"…"}`.
enum UploadDeleteLinkItem {
    /// The prefix of every account name.
    static let accountPrefix = "rehost.delete.v1."
    /// The value's format version.
    static let version = 1

    /// The account name of an upload: the attribute names the upload without carrying its URL.
    static func account(for id: String) -> String {
        accountPrefix + SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private struct Value: Codable {
        let version: Int
        let deleteURL: String
    }

    /// The bytes kept for `link`.
    static func encode(_ link: RehostDeleteLink) -> Data {
        // Encoding two plain values into JSON cannot fail.
        (try? JSONEncoder().encode(Value(version: version, deleteURL: link.url.absoluteString))) ?? Data()
    }

    /// The link the bytes hold, checked again against `host`; nil for another version or shape.
    static func decode(_ data: Data, host: String) -> RehostDeleteLink? {
        guard let value = try? JSONDecoder().decode(Value.self, from: data), value.version == version else { return nil }
        return RehostDeleteLink(value.deleteURL, host: host)
    }
}

/// The five `SecItem` calls, so tests check the exact queries without a signed host.
protocol UploadDeleteLinkKeychainCalls: Sendable {
    /// `SecItemCopyMatching`; the result is `Data`, or an array of attribute dictionaries.
    func copyMatching(_ query: [String: Any]) -> (status: OSStatus, result: AnyObject?)
    /// `SecItemAdd`.
    func add(_ attributes: [String: Any]) -> OSStatus
    /// `SecItemUpdate`.
    func update(_ query: [String: Any], _ attributes: [String: Any]) -> OSStatus
    /// `SecItemDelete`.
    func delete(_ query: [String: Any]) -> OSStatus
}

/// The real Keychain.
struct SystemUploadDeleteLinkKeychainCalls: UploadDeleteLinkKeychainCalls {
    func copyMatching(_ query: [String: Any]) -> (status: OSStatus, result: AnyObject?) {
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (status, result)
    }

    func add(_ attributes: [String: Any]) -> OSStatus { SecItemAdd(attributes as CFDictionary, nil) }

    func update(_ query: [String: Any], _ attributes: [String: Any]) -> OSStatus {
        SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    }

    func delete(_ query: [String: Any]) -> OSStatus { SecItemDelete(query as CFDictionary) }
}

/// The links in synchronizable generic-password items (`AfterFirstUnlock`: a `ThisDeviceOnly` class cannot sync), which
/// iCloud Keychain carries end to end encrypted to the user's other devices (ADR 0013 Amendment 8).
struct KeychainUploadDeleteLinks: UploadDeleteLinks {
    /// `kSecAttrService`: the bundle identifier and `.rehost.delete`, a service of the links' own, so `removeAll()` can never
    /// reach the account copy of LOT-173, which uses the bundle identifier (ADR 0013 Amendment 8).
    let service: String

    /// The links' service for a bundle identifier.
    static func service(bundleIdentifier: String) -> String { bundleIdentifier + ".rehost.delete" }
    private let calls: any UploadDeleteLinkKeychainCalls

    /// Links under `service`, through `calls`.
    init(
        service: String = Self.service(bundleIdentifier: Bundle.main.bundleIdentifier ?? "SwiftHFR"),
        calls: any UploadDeleteLinkKeychainCalls = SystemUploadDeleteLinkKeychainCalls()
    ) {
        self.service = service
        self.calls = calls
    }

    /// The query of every link item (or of one, with `account`). `kSecAttrSynchronizable` is explicit: without it a query
    /// matches only device-only items.
    func query(account: String? = nil) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrSynchronizable as String: true,
            kSecUseDataProtectionKeychain as String: true
        ]
        if let account { query[kSecAttrAccount as String] = account }
        return query
    }

    func save(_ link: RehostDeleteLink, for id: String) throws {
        let item = query(account: UploadDeleteLinkItem.account(for: id))
        let attributes: [String: Any] = [
            kSecValueData as String: UploadDeleteLinkItem.encode(link),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let status = calls.update(item, attributes)
        if status == errSecItemNotFound {
            let added = calls.add(item.merging(attributes) { _, new in new })
            guard added == errSecSuccess else { throw UploadDeleteLinkError(status: added) }
        } else if status != errSecSuccess {
            throw UploadDeleteLinkError(status: status)
        }
    }

    func link(for id: String, host: String) throws -> RehostDeleteLink? {
        var item = query(account: UploadDeleteLinkItem.account(for: id))
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitOne
        let (status, result) = calls.copyMatching(item)
        switch status {
        case errSecSuccess: return (result as? Data).flatMap { UploadDeleteLinkItem.decode($0, host: host) }
        case errSecItemNotFound: return nil
        default: throw UploadDeleteLinkError(status: status)
        }
    }

    func remove(for id: String) throws {
        let status = calls.delete(query(account: UploadDeleteLinkItem.account(for: id)))
        guard status == errSecSuccess || status == errSecItemNotFound else { throw UploadDeleteLinkError(status: status) }
    }

    func removeAll() throws {
        let status = calls.delete(query())
        guard status == errSecSuccess || status == errSecItemNotFound else { throw UploadDeleteLinkError(status: status) }
    }

    func ids(withLinks ids: [String]) throws -> Set<String> {
        var all = query()
        all[kSecReturnAttributes as String] = true
        all[kSecMatchLimit as String] = kSecMatchLimitAll
        let (status, result) = calls.copyMatching(all)
        switch status {
        case errSecSuccess:
            let accounts = Set(((result as? [[String: Any]]) ?? []).compactMap { $0[kSecAttrAccount as String] as? String })
            return Set(ids.filter { accounts.contains(UploadDeleteLinkItem.account(for: $0)) })
        case errSecItemNotFound: return []
        default: throw UploadDeleteLinkError(status: status)
        }
    }
}

/// Links in memory: the default of `ImageUploadServices` outside the app (tests, previews), so nothing reaches a Keychain.
final class InMemoryUploadDeleteLinks: UploadDeleteLinks {
    private let links = Mutex<[String: RehostDeleteLink]>([:])

    /// The ids holding a link.
    var storedIDs: Set<String> { links.withLock { Set($0.keys) } }

    func save(_ link: RehostDeleteLink, for id: String) throws { links.withLock { $0[id] = link } }

    func link(for id: String, host: String) throws -> RehostDeleteLink? {
        links.withLock { $0[id] }.flatMap { RehostDeleteLink($0.url.absoluteString, host: host) }
    }

    func remove(for id: String) throws { _ = links.withLock { $0.removeValue(forKey: id) } }

    func ids(withLinks ids: [String]) throws -> Set<String> { links.withLock { Set(ids.filter($0.keys.contains)) } }

    func removeAll() throws { links.withLock { $0.removeAll() } }
}
