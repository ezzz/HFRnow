// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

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
    /// Skipped, not passed, where the machine has no iCloud identity token (a CI runner without an Apple ID).
    private static let hasToken = FileManager.default.ubiquityIdentityToken != nil

    @Test(.enabled(if: hasToken)) func theTokenDecodesAsNSDataAndMatchesTheCurrentAccount() throws {
        let store = UbiquitousKeyValueStore()
        let token = try #require(FileManager.default.ubiquityIdentityToken)
        let archive = try NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
        let decoded = try #require(try NSKeyedUnarchiver.unarchivedObject(ofClass: NSData.self, from: archive))
        #expect(decoded.isEqual(token))
        let identity = try #require(store.accountIdentity())
        #expect(store.isCurrentAccount(identity))
        #expect(store.isCurrentAccount(nil) == false)
        #expect(store.isCurrentAccount(Data([1, 2, 3]).base64EncodedString()) == false)
    }

    @Test(.enabled(if: hasToken)) func aStoredIdentityOfAnotherClassIsNotDecodedAsAnObject() throws {
        let store = UbiquitousKeyValueStore()
        let archive = try NSKeyedArchiver.archivedData(withRootObject: IdentityProbe(), requiringSecureCoding: true)
        IdentityProbe.decoded.withLock { $0 = 0 }
        #expect(store.isCurrentAccount(archive.base64EncodedString()) == false)
        #expect(IdentityProbe.decoded.withLock { $0 } == 0)
    }
}
#endif
