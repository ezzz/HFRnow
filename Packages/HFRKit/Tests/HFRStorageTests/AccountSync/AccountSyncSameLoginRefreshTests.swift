import Foundation
import HFRModels
import Testing
@testable import HFRStorage

/// #1416: a refresh push never re-adopts a same-login copy whose cookies expire far later than the forum's.
@Suite struct AccountSyncSameLoginRefreshTests {
    /// Two devices sharing `x`, the second one bootstrapped from the first.
    private func sharedPair(_ item: InMemorySecureDataItem) throws -> (SyncDevice, SyncDevice) {
        let deviceA = try SyncDevice(item: item, accounts: [expiringAccount("x", expires: moment(1_000))])
        try deviceA.switchOn(at: 100)
        let deviceB = try SyncDevice(item: item)
        let boot = try deviceB.reconcile(at: 110)
        #expect(boot.bootstrapped)
        try deviceB.reconcile(at: 120)
        return (deviceA, deviceB)
    }

    // #1416: a refresh pushes the cookies the forum just confirmed; a same-login copy whose expiry is far ahead of them never
    // replaces them (it would be a check -> adopt -> check loop), and an idle device still adopts that copy at its reconcile.
    @Test func aRefreshIsNeverReplacedByASameLoginCopyFarAhead() throws {
        let item = InMemorySecureDataItem()
        let (deviceA, deviceB) = try sharedPair(item)
        let thirtyDays: TimeInterval = 30 * 24 * 3_600
        // The copy ends up 40 days ahead (a longer lifetime than the forum gives today).
        try deviceA.renewExpiries("x", expires: moment(40 * 24 * 3_600), at: 200)
        for step in 1...5 {
            let time = TimeInterval(300 + step * 10)
            let expires = moment(thirtyDays + time)
            let report = try deviceB.renewExpiries("x", expires: expires, at: time)
            #expect(report.replaced.isEmpty, "a refresh took the copy's cookies back")
            #expect(deviceB.expiry(of: "x") == expires, "the confirmed cookies were replaced by the copy's")
        }
        // The copy keeps the longer expiry (the device lags no more than the margin behind it: nothing to write).
        let echo = try deviceA.reconcile(at: 400)
        #expect(echo.replaced.isEmpty)
        #expect(deviceA.expiry(of: "x") == moment(40 * 24 * 3_600))
    }

    @Test func aRefreshStillWritesItsCookiesToACopyThatLagsPastTheMargin() throws {
        let item = InMemorySecureDataItem()
        let (deviceA, deviceB) = try sharedPair(item)
        let renewed = moment(1_000 + sevenDays + 1)
        let report = try deviceA.renewExpiries("x", expires: renewed, at: 200)
        #expect(report.itemWritten)
        #expect(report.replaced.isEmpty)
        #expect(try deviceB.reconcile(at: 210).replaced == ["x"])
    }
}
