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

/// A Keychain item double that records on which thread it was read.
private final class ThreadRecordingItem: SecureDataItem {
    private let inner = InMemorySecureDataItem()
    private let threads = Mutex<[Bool]>([])

    /// For each read, whether it ran on the main thread.
    var readsOnMainThread: [Bool] { threads.withLock { $0 } }

    func read() throws -> Data? {
        threads.withLock { $0.append(Thread.isMainThread) }
        return try inner.read()
    }

    func write(_ data: Data) throws { try inner.write(data) }
}

/// #1499: how often the accounts' Keychain item is called, and from where.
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

    @Test func theForegroundReconcileReadsTheKeychainOffTheMainThread() async throws {
        let store = try InMemoryCredentialStore(accounts: [Fake.account("user1", main: true)])
        let item = ThreadRecordingItem(), state = ThreadRecordingItem()
        let sync = AccountSync(accounts: store, item: item, state: state)
        let model = AccountsModel(
            store: store, loginService: ScriptedLogin([]), checker: ForumSessionCheck(refresher: ScriptedRefresher([:])),
            avatars: RecordingAvatars(), sync: sync
        )

        await model.reconcileAccountSyncOffMain()

        let reads = state.readsOnMainThread + item.readsOnMainThread
        #expect(!reads.isEmpty)
        #expect(!reads.contains(true), "a Keychain read ran on the main thread")
    }
}
