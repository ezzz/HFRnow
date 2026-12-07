import Foundation
import HFRModels
import Synchronization
import Testing
@testable import HFRStorage

/// A Keychain item double that counts its reads and writes.
final class CountingItem: SecureDataItem {
    let inner: InMemorySecureDataItem
    private let counts = Mutex((reads: 0, writes: 0))

    init(_ inner: InMemorySecureDataItem = InMemorySecureDataItem()) { self.inner = inner }

    var reads: Int { counts.withLock { $0.reads } }
    var writes: Int { counts.withLock { $0.writes } }

    func read() throws -> Data? {
        counts.withLock { $0.reads += 1 }
        return try inner.read()
    }

    func write(_ data: Data) throws {
        counts.withLock { $0.writes += 1 }
        try inner.write(data)
    }
}

/// A credential store double that counts its loads and updates.
final class CountingCredentialStore: CredentialStore {
    let inner: InMemoryCredentialStore
    private let counts = Mutex((loads: 0, updates: 0))

    init(_ inner: InMemoryCredentialStore) { self.inner = inner }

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

/// #1499: how often the account sync reads and writes the Keychain at a foreground and after a valid session check.
@Suite struct AccountSyncCallCountTests {
    /// Another device with the switch on, and this device (switch off, one account of its own) over counting doubles.
    private struct OffDevice {
        let sync: AccountSync
        let shared: CountingItem
        let state: CountingItem
        let accounts: CountingCredentialStore
    }

    private func offDevice() throws -> OffDevice {
        let item = InMemorySecureDataItem()
        let other = try SyncDevice(item: item, accounts: [fakeAccount("w")])
        try other.switchOn(at: 100)
        let shared = CountingItem(item), state = CountingItem()
        let accounts = CountingCredentialStore(try InMemoryCredentialStore(accounts: [fakeAccount("x")]))
        let clock = SyncTestClock(200)
        let sync = AccountSync(accounts: accounts, item: shared, state: state, clock: { clock.now })
        return OffDevice(sync: sync, shared: shared, state: state, accounts: accounts)
    }

    @Test func aSecondForegroundWithTheSwitchOffReadsNeitherTheCopyNorMoreThanTheStateOnce() throws {
        let device = try offDevice()
        #expect(try device.sync.reconcile() == AccountSyncReport())
        let (copyReads, stateReads) = (device.shared.reads, device.state.reads)
        let (loads, stateWrites) = (device.accounts.loads, device.state.writes)

        #expect(try device.sync.reconcile() == AccountSyncReport())

        #expect(device.shared.reads == copyReads, "the synchronizable item was read again with nothing to act on")
        #expect(device.state.reads - stateReads <= 1)
        #expect(device.accounts.loads == loads)
        #expect(device.state.writes == stateWrites)
    }

    @Test func theCopyIsReadAgainOnceTheDeviceChangedState() throws {
        let device = try offDevice()
        try device.sync.reconcile()
        try device.sync.reconcile()
        let reads = device.shared.reads
        _ = try device.sync.switchOn()
        #expect(device.shared.reads > reads)
        let afterSwitchOn = device.shared.reads
        try device.sync.reconcile()
        #expect(device.shared.reads > afterSwitchOn, "a device with the switch on reads the copy at each foreground")
    }

    @Test func aLocalChangeRearmsTheForegroundRead() throws {
        let device = try offDevice()
        try device.sync.reconcile()
        try device.sync.reconcile()
        let reads = device.shared.reads
        _ = try device.sync.localChange(.login(pseudo: "x"))
        try device.sync.reconcile()
        #expect(device.shared.reads > reads)
    }

    @Test func aRefreshWithTheSwitchOffAndTheSameLoginWritesNoState() throws {
        let device = try offDevice()
        _ = try device.sync.localChange(.refresh(pseudo: "x"))
        let writes = device.state.writes
        _ = try device.sync.localChange(.refresh(pseudo: "x"))
        _ = try device.sync.localChange(.refresh(pseudo: "x"))
        #expect(device.state.writes == writes, "an unchanged state was written again")
    }

    @Test func aRefreshWithNewLoginCookiesIsStampedAgain() throws {
        let item = InMemorySecureDataItem()
        let device = try SyncDevice(item: item, accounts: [fakeAccount("x")])
        try device.refresh("x", cookie: "fake-1", at: 100)
        let before = try device.sync.state().stamps["x"]
        try device.refresh("x", cookie: "fake-1", at: 200)
        #expect(try device.sync.state().stamps["x"] == before, "the same login was stamped again")
        try device.refresh("x", cookie: "fake-2", at: 300)
        #expect(try device.sync.state().stamps["x"]?.credentialsAt == moment(300))
    }

    /// The state is read from its item at each operation (no copy kept): bytes damaged meanwhile are seen (#1200 P3).
    @Test func stateBytesDamagedAfterAnOperationAreSeenAtTheNext() throws {
        let item = InMemorySecureDataItem()
        let device = try SyncDevice(item: item, accounts: [fakeAccount("x")])
        try device.switchOn(at: 100)
        device.state.data = Data("garbage".utf8)
        #expect(throws: AccountSyncError.damagedState) { try device.sync.reconcile() }
        #expect(throws: AccountSyncError.damagedState) { try device.sync.state() }
        #expect(device.state.data == Data("garbage".utf8))
    }
}
