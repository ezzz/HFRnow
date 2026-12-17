// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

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

    /// #1786, Fable's round-2 finding on #1778: the guard after the merge. An erase that lands while a merge saves the trimmed
    /// history must not let that merge push the history it read to a cloud that holds no key any more. Deterministic: the
    /// history file's save hook starts the erase and waits until the erase has written the device file, then the merge goes on.
    @Test func anEraseDuringTheMergeNeverLetsItPushTheOldHistory() async throws {
        let persistence = HookedPersistence(RehostUploadHistoryDocument())
        let device = await Self.device(persistence: persistence)
        #expect(device.cloud.value(forKey: Self.key) == nil)
        // 101 removals appear in the file after the start: the next merge trims them to 100 and saves, with no cloud key.
        let removals = (1...101).map { RehostUploadRemoval(id: "gone-\($0)", removedAt: SmallStoreTestSupport.date(Double($0))) }
        persistence.document = RehostUploadHistoryDocument(removals: removals)
        _ = await device.history.reload()

        let erasing = ErasingTask()
        let sync = device.sync
        let deviceState = device.deviceState
        persistence.onSave = {
            persistence.onSave = {}
            let before = deviceState.saveCount
            erasing.task = Task.detached { await sync.eraseRehostHistory() }
            // The erase counts its generation, then writes the device file: wait for that write, with a deadline.
            let deadline = Date().addingTimeInterval(10)
            while deviceState.saveCount == before, Date() < deadline { Thread.sleep(forTimeInterval: 0.001) }
            erasing.sawWrite = deviceState.saveCount != before
        }
        await device.sync.handle(.listsChanged)
        let erased = await erasing.task?.value
        try #require(erased != nil, "the merge saved, so the hook ran")
        // Without the wait the merge would have gone first and the erase's own key removal hidden a missing guard.
        try #require(erasing.sawWrite, "the erase wrote the device file while the merge was saving")
        #expect(device.cloud.value(forKey: Self.key) == nil, "the merge pushed the pre-erase history")
        let document = try #require(await device.history.document())
        #expect(document.images.isEmpty && document.removals.isEmpty)
    }

    /// #1786: `dropQuarantined([rehostHistoryKey])` in the erase. A history set aside for the Apple ID that is signed in (it
    /// could not be restored: the local one was not empty) does not come back once the history was erased (Amendment 8).
    @Test func aHistorySetAsideForTheSignedInAppleIDDoesNotComeBackAfterTheErase() async throws {
        let aside = RehostHistoryEnvelope(RehostUploadHistoryDocument(images: Self.images(7...8)), limit: 100).value
        let file = SyncedListsDeviceState(
            owner: "apple-1",
            quarantine: ["apple-1": SyncQuarantineEntry(savedAt: SmallStoreTestSupport.date(9_000), values: [Self.key: aside])]
        )
        let device = await Self.device(images: Self.images(1...2), deviceFile: file)
        // Not restorable now: the local history is not empty.
        #expect(device.deviceState.saved?.quarantine["apple-1"]?.values[Self.key] == aside)
        #expect(await device.sync.eraseRehostHistory())
        #expect(device.deviceState.saved?.quarantine["apple-1"] == nil, "the set-aside copy went with the erase")
        // The next restore opportunity, with an empty history: nothing comes back.
        await device.switchAppleID(to: "apple-2", values: [:])
        await device.switchAppleID(to: "apple-1", values: [:])
        #expect(await device.history.images().isEmpty)
    }

    @Test func theMarkerIsNeverAnAccountKey() {
        let marker = SyncedListsStore.rehostHistoryErasure
        #expect(AccountKey.make(marker) != marker)
    }
}

/// The erase a save hook starts (`anEraseDuringTheMergeNeverLetsItPushTheOldHistory`): one task, read after the hook ran.
private final class ErasingTask: @unchecked Sendable {
    // Written by the save hook, read by the test once the merge returned: never at the same time.
    var task: Task<Bool, Never>?
    var sawWrite = false
}
