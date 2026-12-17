// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Testing
@testable import HFRStorage

/// A catalogue key that becomes synced in a later build meets the cloud once (#1148, ADR 0013 Amendment 6). Its only such key,
/// `embedded_videos`, is no setting since #1903, so these tests sync a key of their own.
@Suite struct SyncedSettingsStoreNewKeysTests {
    private static let key = "later_synced_key"
    private static let laterKeys = SettingKey.syncedKeys.union([key])

    /// A device file of the build before the key synced: identity recorded, the keys merged then.
    private static func olderDeviceFile() -> InMemorySmallStorePersistence<SyncDeviceStateDocument> {
        InMemorySmallStorePersistence(SyncDeviceStateDocument(
            identityRecorded: true, knownIdentity: "account-1", mergedKeys: SettingKey.syncedKeys
        ))
    }

    private static func launch(
        local: SettingRawValue?, cloud: SyncedValue?, deviceState: InMemorySmallStorePersistence<SyncDeviceStateDocument>
    ) -> (local: InMemorySettingsStore, cloud: InMemorySyncedKeyValueStore) {
        let localStore = InMemorySettingsStore(local.map { [key: $0] } ?? [:])
        let cloudStore = InMemorySyncedKeyValueStore(cloud.map { [key: $0] } ?? [:], identity: "account-1")
        _ = SyncedSettingsStore(local: localStore, cloud: cloudStore, deviceState: deviceState, syncedKeys: laterKeys)
        return (localStore, cloudStore)
    }

    @Test func anUpgradedDevicePushesItsLocalValueWhenTheCloudHasNone() {
        let stores = Self.launch(local: .string("no"), cloud: nil, deviceState: Self.olderDeviceFile())
        #expect(stores.local.rawValue(forKey: Self.key) == .string("no"))
        #expect(stores.cloud.value(forKey: Self.key) == .string("no"))
    }

    @Test func anUpgradedDeviceTakesTheCloudsValue() {
        let stores = Self.launch(local: .string("no"), cloud: .string("both"), deviceState: Self.olderDeviceFile())
        #expect(stores.local.rawValue(forKey: Self.key) == .string("both"))
    }

    @Test func theMergeHappensOnceAndLaterLaunchesLeaveTheKeyAlone() {
        let deviceState = Self.olderDeviceFile()
        _ = Self.launch(local: .string("no"), cloud: nil, deviceState: deviceState)
        // Same device file, the key gone from the cloud since (another device reset it): not pushed again.
        let second = Self.launch(local: .string("no"), cloud: nil, deviceState: deviceState)
        #expect(second.cloud.value(forKey: Self.key) == nil)
    }

    /// A file written before the field existed predates every later key: it decodes, and nothing is merged at launch.
    @Test func aDeviceFileWrittenBeforeTheFieldDecodesAndMergesNothing() throws {
        let json = #"{"version":1,"identityRecorded":true,"knownIdentity":"account-1","quarantine":{}}"#
        let document = try JSONDecoder().decode(SyncDeviceStateDocument.self, from: Data(json.utf8))
        #expect(document.identityRecorded)
        #expect(document.knownIdentity == "account-1")
        let localStore = InMemorySettingsStore([Self.key: .string("no")])
        let cloudStore = InMemorySyncedKeyValueStore([:], identity: "account-1")
        _ = SyncedSettingsStore(
            local: localStore, cloud: cloudStore, deviceState: InMemorySmallStorePersistence(document), syncedKeys: Self.laterKeys
        )
        #expect(cloudStore.value(forKey: Self.key) == nil)
        #expect(localStore.rawValue(forKey: Self.key) == .string("no"))
    }
}
