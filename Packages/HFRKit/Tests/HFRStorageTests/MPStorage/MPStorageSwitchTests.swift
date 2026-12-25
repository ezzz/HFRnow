// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Testing
@testable import HFRStorage

/// #2035: one switch for the app, legacy's `mpstorage_active`, and its first value from the states earlier builds kept per account.
@Suite struct MPStorageSwitchTests {
    private static let raw = MPStorageSyncStateStoreTests.raw

    @Test func itIsOffByDefaultUnderLegacysKey() {
        let settings = InMemorySettingsStore()
        let appSwitch = MPStorageSwitch(settings: settings)
        #expect(!appSwitch.isOn)
        appSwitch.set(true)
        #expect(appSwitch.isOn && settings.rawValue(forKey: "mpstorage_active") == .bool(true))
        #expect(MPStorageSwitch(settings: settings).isOn, "kept for the next launch")
    }

    @Test(arguments: [(MPStorageSyncState.on, true), (.off, false), (.declined, false)])
    func theCurrentAccountsChoiceIsTheFirstValue(state: MPStorageSyncState, expected: Bool) {
        // The legacy key an update left there says the opposite: the choice made in the app since wins.
        let settings = InMemorySettingsStore(["mpstorage_active": .bool(!expected), "mpstorage.alice": Self.raw(state)])
        let appSwitch = MPStorageSwitch(settings: settings)
        appSwitch.adoptState(of: "Alice")
        #expect(appSwitch.isOn == expected)
        #expect(settings.rawValue(forKey: "mpstorage.alice") == Self.raw(state), "the record is neither written nor deleted")
    }

    /// An account without a choice keeps what the legacy app left: an update from it keeps the member's switch.
    @Test(arguments: [true, false])
    func withoutAChoiceLegacysSwitchStands(stored: Bool) {
        let appSwitch = MPStorageSwitch(settings: InMemorySettingsStore(["mpstorage_active": .bool(stored)]))
        appSwitch.adoptState(of: "Alice")
        #expect(appSwitch.isOn == stored)
    }

    @Test func aRecordThisBuildCannotReadIsOff() {
        let settings = InMemorySettingsStore(["mpstorage_active": .bool(true), "mpstorage.alice": .string("on")])
        let appSwitch = MPStorageSwitch(settings: settings)
        appSwitch.adoptState(of: "Alice")
        #expect(!appSwitch.isOn)
    }

    /// Read once: neither the next account nor the next launch reads a record again.
    @Test func theRecordsAreIgnoredAfterTheFirstValue() {
        let settings = InMemorySettingsStore(["mpstorage.alice": Self.raw(.off), "mpstorage.bob": Self.raw(.on)])
        let appSwitch = MPStorageSwitch(settings: settings)
        appSwitch.adoptState(of: "Alice")
        appSwitch.adoptState(of: "Bob")
        #expect(!appSwitch.isOn)
        appSwitch.set(true)
        appSwitch.adoptState(of: "Alice")
        #expect(appSwitch.isOn)
    }

    @Test func aChoiceMadeInTheAppIsNeverReplacedByARecord() {
        let settings = InMemorySettingsStore(["mpstorage.alice": Self.raw(.on)])
        let appSwitch = MPStorageSwitch(settings: settings)
        appSwitch.set(false)
        appSwitch.adoptState(of: "Alice")
        #expect(!appSwitch.isOn)
    }
}
