import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Synchronization
import Testing

/// A credential store that counts its loads and updates.
private final class CountingAccountStore: CredentialStore {
    let inner: InMemoryCredentialStore
    private let counts = Mutex((loads: 0, updates: 0))

    init(accounts: [Account]) throws {
        inner = try InMemoryCredentialStore(accounts: accounts)
    }

    var loads: Int { counts.withLock { $0.loads } }
    var updates: Int { counts.withLock { $0.updates } }

    func load() throws -> AccountBook {
        counts.withLock { $0.loads += 1 }
        return try inner.load()
    }

    func update<Value>(_ body: (inout AccountBook) throws -> Value) throws -> Value {
        counts.withLock { $0.updates += 1 }
        return try inner.update(body)
    }

    func removeAll() throws { try inner.removeAll() }
}

/// #1499: how often the accounts' Keychain item is called.
@MainActor
struct AccountsModelKeychainCallTests {
    /// Today one `update` plus a second `load` of the whole book, to publish what the write-back just returned.
    @Test func aSessionCheckThatEndsValidReadsTheBookOnceAndWritesItOnce() async throws {
        let store = try CountingAccountStore(accounts: [Fake.account("user1", main: true)])
        let model = makeModel(store: store, checker: ScriptedChecker(["user1": .valid], refreshedPass: "fake-renewed"))

        await model.restore()

        #expect(model.rows.first?.status == .valid)
        #expect(store.loads <= 1, "the book was read again to publish what the write-back returned")
        #expect(store.updates <= 1)
    }
}
