// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Testing
@testable import HFRStorage

/// The per-account records earlier builds stored, `mpstorage.<account key>` (ADR 0013 §7): read, never written (#2035).
@Suite struct MPStorageSyncStateStoreTests {
    static let date = Date(timeIntervalSince1970: 1_800_000_000)

    static func raw(_ state: MPStorageSyncState) -> SettingRawValue {
        .string(#"{"decidedAt":"2027-01-15T08:00:00Z","state":"\#(state.rawValue)"}"#)
    }

    @Test func noRecordIsUnasked() {
        let store = MPStorageSyncStateStore(settings: InMemorySettingsStore())
        #expect(store.record(for: "Alice") == .unasked)
    }

    @Test func theKeyIsThePrefixAndTheFrozenAccountKey() {
        #expect(MPStorageSyncStateStore.key(for: "Al\u{200B}ice") == "mpstorage.alice")
        #expect(MPStorageSyncStateStore.key(for: "\u{200B}") == nil)
    }

    @Test(arguments: MPStorageSyncState.allCases)
    func aStoredStateIsReadForItsAccountOnly(_ state: MPStorageSyncState) {
        let store = MPStorageSyncStateStore(settings: InMemorySettingsStore(["mpstorage.alice": Self.raw(state)]))
        #expect(store.record(for: "Alice") == MPStorageSyncRecord(state: state, decidedAt: Self.date))
        #expect(store.record(for: "Bob") == .unasked)
    }

    /// A list a build of #859 stored does not prevent the state from being read.
    @Test func aStoredDisabledListIsTolerated() {
        let store = MPStorageSyncStateStore(settings: InMemorySettingsStore(
            ["mpstorage.alice": .string(#"{"decidedAt":"2027-01-15T08:00:00Z","disabled":["blacklist","superFavs"],"state":"on"}"#)]))
        #expect(store.record(for: "Alice")?.state == .on)
    }

    @Test(arguments: [
        SettingRawValue.bool(true),
        .string("on"),
        .string(#"{"decidedAt":"2027-01-15T08:00:00Z","state":"paused"}"#)
    ])
    func aValueThisBuildCannotReadIsUnreadable(_ raw: SettingRawValue) {
        #expect(MPStorageSyncStateStore(settings: InMemorySettingsStore(["mpstorage.alice": raw])).record(for: "Alice") == nil)
    }

    /// The case was renamed, its wire name was not.
    @Test func theIgnoreListKeepsItsWireName() {
        #expect(MPStorageFunction.ignoreList.rawValue == "blacklist")
        #expect(MPStorageFunction(rawValue: "blacklist") == .ignoreList)
    }
}
