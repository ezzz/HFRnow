import Foundation
import Testing
@testable import HFRStorage

/// A catalogue key that becomes synced in a later build (« Vidéos », #1148, ADR 0013 Amendment 6) meets the cloud once.
@Suite struct SyncedSettingsStoreNewKeysTests {
    private static let key = SettingKey.embeddedVideos.key

    /// A device file as the build before #1148 wrote it: identity recorded, no `mergedKeys`.
    private static func olderDeviceFile() -> InMemorySmallStorePersistence<SyncDeviceStateDocument> {
        InMemorySmallStorePersistence(SyncDeviceStateDocument(identityRecorded: true, knownIdentity: "account-1"))
    }

    private static func launch(
        local: SettingRawValue?, cloud: SyncedValue?, deviceState: InMemorySmallStorePersistence<SyncDeviceStateDocument>
    ) -> (local: InMemorySettingsStore, cloud: InMemorySyncedKeyValueStore) {
        let localStore = InMemorySettingsStore(local.map { [key: $0] } ?? [:])
        let cloudStore = InMemorySyncedKeyValueStore(cloud.map { [key: $0] } ?? [:], identity: "account-1")
        _ = SyncedSettingsStore(local: localStore, cloud: cloudStore, deviceState: deviceState)
        return (localStore, cloudStore)
    }

    @Test func anUpgradedDevicePushesItsLocalVideosValueWhenTheCloudHasNone() {
        let stores = Self.launch(local: .string("no"), cloud: nil, deviceState: Self.olderDeviceFile())
        #expect(stores.local.rawValue(forKey: Self.key) == .string("no"))
        #expect(stores.cloud.value(forKey: Self.key) == .string("no"))
    }

    @Test func anUpgradedDeviceTakesTheCloudsVideosValue() {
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

    @Test func aDeviceFileWrittenBeforeTheFieldStillDecodes() throws {
        let json = #"{"version":1,"identityRecorded":true,"knownIdentity":"account-1","quarantine":{}}"#
        let document = try JSONDecoder().decode(SyncDeviceStateDocument.self, from: Data(json.utf8))
        #expect(document.identityRecorded)
        #expect(document.knownIdentity == "account-1")
        let stores = Self.launch(local: .string("no"), cloud: nil, deviceState: InMemorySmallStorePersistence(document))
        #expect(stores.cloud.value(forKey: Self.key) == .string("no"))
    }
}
