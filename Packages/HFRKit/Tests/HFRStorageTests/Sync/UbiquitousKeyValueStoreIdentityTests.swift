#if canImport(Darwin)
import Foundation
import Synchronization
import Testing
@testable import HFRStorage

/// Counts how many times an archive of this class was turned back into an object.
@objc(HFRStorageTestsIdentityProbe)
final class IdentityProbe: NSObject, NSSecureCoding {
    static let supportsSecureCoding = true
    static let decoded = Mutex(0)
    override init() { super.init() }
    func encode(with coder: NSCoder) { coder.encode("probe", forKey: "name") }
    required init?(coder: NSCoder) {
        IdentityProbe.decoded.withLock { $0 += 1 }
        super.init()
    }
}

/// How the stored account identity is read back (#1596). The token's own class is `NSData`: the stored archive is decoded
/// as that class only.
@Suite struct UbiquitousKeyValueStoreIdentityTests {
    @Test func theCurrentIdentityIsTheCurrentAccount() {
        let store = UbiquitousKeyValueStore()
        // No iCloud account on this machine: nothing to compare.
        guard let identity = store.accountIdentity() else { return }
        #expect(store.isCurrentAccount(identity))
        #expect(store.isCurrentAccount(nil) == false)
        #expect(store.isCurrentAccount(Data([1, 2, 3]).base64EncodedString()) == false)
    }

    @Test func aStoredIdentityOfAnotherClassIsNotDecodedAsAnObject() throws {
        let store = UbiquitousKeyValueStore()
        guard store.accountIdentity() != nil else { return }
        let archive = try NSKeyedArchiver.archivedData(withRootObject: IdentityProbe(), requiringSecureCoding: true)
        IdentityProbe.decoded.withLock { $0 = 0 }
        #expect(store.isCurrentAccount(archive.base64EncodedString()) == false)
        #expect(IdentityProbe.decoded.withLock { $0 } == 0)
    }
}
#endif
