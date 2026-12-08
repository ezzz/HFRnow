import Foundation
import HFRModels
import Testing
@testable import HFRStorage

/// « Effacer l'historique des uploads et ses liens » through the sync (#1754, ADR 0013 Amendment 8): the cloud key first, deferred
/// while signed out, as an account erase (Amendment 7).
extension SyncedListsStoreRehostTests {
    @Test func erasingRemovesTheCloudKeyAndEmptiesTheDeviceHistory() async throws {
        let device = await Self.device(owner: nil, images: Self.images(1...3))
        try await device.remove(Self.image(1))
        #expect(device.cloudHistory() != nil)
        #expect(await device.sync.eraseRehostHistory())
        #expect(device.cloud.value(forKey: Self.key) == nil, "removed, never written empty")
        let document = try #require(await device.history.document())
        #expect(document.images.isEmpty && document.removals.isEmpty)
        // A later local change starts a new cloud history, without the erased uploads.
        try await device.upload(Self.image(9))
        #expect(device.cloudHistory()?.items == [Self.image(9)])
    }

    /// As for an account (Amendment 7): signed out, the removal waits in the device file, and runs when that Apple ID is
    /// back, before its cloud history could be merged into the emptied one.
    @Test func signedOutTheKeyRemovalWaitsForTheAppleIDThenRunsFirst() async throws {
        let other = RehostHistoryEnvelope(RehostUploadHistoryDocument(images: Self.images(5...6)), limit: 100)
        let device = await Self.device(cloud: [Self.key: other.value], images: Self.images(5...6))
        await device.switchAppleID(to: nil, values: [Self.key: other.value])
        #expect(await !device.sync.eraseRehostHistory())
        #expect(device.cloud.value(forKey: Self.key) == other.value, "nothing is written while signed out")
        #expect(await device.history.images().isEmpty)
        #expect(device.deviceState.saved?.erasures["apple-1"] == [SyncedListsStore.rehostHistoryErasure])
        await device.switchAppleID(to: "apple-1", values: [Self.key: other.value])
        #expect(device.cloud.value(forKey: Self.key) == nil)
        #expect(await device.history.images().isEmpty, "the cloud's uploads did not come back")
        #expect(device.deviceState.saved?.erasures["apple-1"] == nil)
    }

    /// A history set aside for another Apple ID stays in the device file and comes back with it (Amendment 8).
    @Test func aHistorySetAsideForAnotherAppleIDSurvivesTheErase() async throws {
        let device = await Self.device(images: Self.images(1...2))
        await device.switchAppleID(to: "apple-2")
        #expect(await device.history.images().isEmpty)
        await device.sync.eraseRehostHistory()
        await device.switchAppleID(to: "apple-1", values: [:])
        #expect(await device.history.images() == Self.images(1...2))
    }

    @Test func theMarkerIsNeverAnAccountKey() {
        let marker = SyncedListsStore.rehostHistoryErasure
        #expect(AccountKey.make(marker) != marker)
    }
}
