import Foundation
import HFRModels
import Testing
@testable import HFRStorage

/// #1413 (audit #774): the copy's order is the copy's, this device's order stays this device's.
@Suite struct AccountSyncOrderTests {
    // Two devices holding the same accounts in opposite order must stop writing the item once they agree.
    @Test func devicesWithADifferentOrderStopWritingTheItem() throws {
        let item = InMemorySecureDataItem()
        let deviceA = try SyncDevice(item: item, accounts: [fakeAccount("x"), fakeAccount("y")])
        let deviceB = try SyncDevice(item: item, accounts: [fakeAccount("y"), fakeAccount("x")])
        try deviceA.switchOn(at: 100)
        try deviceB.switchOn(at: 110)
        try deviceA.reconcile(at: 120)
        try deviceB.reconcile(at: 130)
        let writes = item.writeCount
        for step in 1...4 {
            let time = TimeInterval(200 + step * 10)
            #expect(try !deviceA.reconcile(at: time).itemWritten, "A rewrote the item for an order only")
            #expect(try !deviceB.reconcile(at: time + 1).itemWritten, "B rewrote the item for an order only")
        }
        #expect(item.writeCount == writes)
        #expect(deviceA.pseudos == ["x", "y"], "A lost its own order")
        #expect(deviceB.pseudos == ["y", "x"], "B lost its own order")
    }

    // A new key of the device is appended after the copy's entries; the copy's order is kept.
    @Test func theCopyKeepsItsOrderAndNewAccountsAreAppended() throws {
        let remote = [fakeAccount("x"), fakeAccount("y")].map { SyncedAccount(account: $0, stamp: .unknown) }
        let local = try AccountBook(accounts: [fakeAccount("z"), fakeAccount("y"), fakeAccount("x")])
        let merge = AccountSyncMerge(local: local, stamps: [:], localRemoved: [:], remote: remote, remoteRemoved: [:])
        #expect(merge.entries.map(\.account.pseudo) == ["x", "y", "z"])
        #expect(merge.book.accounts.map(\.pseudo) == ["z", "y", "x"])
    }

    // Three devices in three orders, one adding `w` between rounds: all settle, nobody loses an account or its own order.
    @Test func threeDevicesWithThreeOrdersSettleWithoutWrites() throws {
        let item = InMemorySecureDataItem()
        let orders = [["x", "y", "z"], ["z", "y", "x"], ["y", "z", "x"]]
        let devices = try orders.map { try SyncDevice(item: item, accounts: $0.map { fakeAccount($0) }) }
        for (index, device) in devices.enumerated() { try device.switchOn(at: TimeInterval(100 + index * 10)) }
        for round in 0..<2 {
            for (index, device) in devices.enumerated() { try device.reconcile(at: TimeInterval(200 + round * 30 + index)) }
        }
        try devices[0].logIn("w", at: 300)
        for round in 0..<3 {
            for (index, device) in devices.enumerated() { try device.reconcile(at: TimeInterval(400 + round * 30 + index)) }
        }
        let writes = item.writeCount
        for (index, device) in devices.enumerated() {
            #expect(try !device.reconcile(at: TimeInterval(600 + index)).itemWritten, "device \(index) rewrote a settled item")
        }
        #expect(item.writeCount == writes)
        for (device, order) in zip(devices, orders) {
            #expect(device.pseudos == order + ["w"], "a device lost an account or its own order: \(device.pseudos)")
        }
    }
}
