// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRClient

/// The per-account sync loop (LOT-130): detection, sync with and without local edits, creation, local-first edits, and the
/// rule that a failure never drops a local edit. The forum side is scripted: no session, no request.
struct MPStorageSyncTests {
    typealias Fixture = MPStorageSyncFixture
    static let post = MPStorageCapture.post

    static func make(
        _ copy: MPStorageSyncCopy = MPStorageSyncCopy(), remote: ScriptedMPStorageRemote
    ) -> (MPStorageSync, InMemoryMPStorageSyncPersistence) {
        let persistence = InMemoryMPStorageSyncPersistence(copy)
        return (MPStorageSync(remote: remote, persistence: persistence), persistence)
    }

    // MARK: Detection

    @Test func detectionReadsTheCachedThreadWithoutSearching() async throws {
        let remote = ScriptedMPStorageRemote(reads: [.success(try Fixture.snapshot(blocking: ["user1"]))])
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post), remote: remote)
        #expect(try await sync.detect(now: Fixture.now) == .found)
        #expect(await remote.calls == [.read(Self.post)])
        let stored = await persistence.stored
        #expect(stored.base == (try Fixture.text(blocking: ["user1"])))
        #expect(stored.lastSync == Fixture.now)
    }

    @Test func aStaleCachedThreadIsSearchedAgain() async throws {
        let remote = ScriptedMPStorageRemote(
            finds: [.success(42)], reads: [.failure(.notAddressed), .success(try Fixture.snapshot(post: 42))]
        )
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post), remote: remote)
        #expect(try await sync.detect(now: Fixture.now) == .found)
        #expect(await remote.calls == [.read(Self.post), .find, .read(42)])
        #expect(await persistence.stored.post == 42)
    }

    @Test("#1200 P1: a cached thread whose first message is not the account's is dropped and searched again")
    func aCachedForeignThreadIsSearchedAgain() async throws {
        let remote = ScriptedMPStorageRemote(
            finds: [.success(42)], reads: [.failure(.editLinkMissing), .success(try Fixture.snapshot(post: 42))]
        )
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post), remote: remote)
        #expect(try await sync.detect(now: Fixture.now) == .found)
        #expect(await remote.calls == [.read(Self.post), .find, .read(42)])
        #expect(await persistence.stored.post == 42)
    }

    @Test func aFailedReadOfTheCachedThreadKeepsItAndDoesNotSearch() async throws {
        let remote = ScriptedMPStorageRemote(reads: [.failure(.network(.offline))])
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post), remote: remote)
        await #expect(throws: MPStorageSyncError.transport(.network(.offline))) { try await sync.detect(now: Fixture.now) }
        #expect(await remote.calls == [.read(Self.post)])
        #expect(await persistence.stored.post == Self.post)
    }

    @Test func noThreadInTheListIsNotFoundAndDated() async throws {
        let remote = ScriptedMPStorageRemote(finds: [.success(nil)])
        let (sync, persistence) = Self.make(remote: remote)
        #expect(try await sync.detect(now: Fixture.now) == .notFound)
        let stored = await persistence.stored
        #expect(stored.lastSearch == Fixture.now)
        #expect(stored.base == nil)
        #expect(stored.lastSync == nil)
    }

    @Test("#1395: a search that stops at its limit is a failure, never not found, but it is dated like one")
    func aSearchThatStopsAtItsLimitIsAFailureNeverNotFound() async throws {
        let remote = ScriptedMPStorageRemote(finds: [.failure(.searchLimitReached(pages: 50))])
        let (sync, persistence) = Self.make(remote: remote)
        await #expect(throws: MPStorageSyncError.transport(.searchLimitReached(pages: 50))) {
            try await sync.detect(now: Fixture.now)
        }
        let stored = await persistence.stored
        #expect(stored.lastSearch == Fixture.now)
        #expect(stored.post == nil)
        #expect(stored.base == nil)
    }

    @Test("#1395: any other failure of the search leaves it undated")
    func aNetworkFailureOfTheSearchIsNotDated() async throws {
        let remote = ScriptedMPStorageRemote(finds: [.failure(.network(.offline))])
        let (sync, persistence) = Self.make(remote: remote)
        await #expect(throws: MPStorageSyncError.transport(.network(.offline))) { try await sync.detect(now: Fixture.now) }
        #expect(await persistence.stored.lastSearch == nil)
    }

    @Test func detectionKeepsTheBaseOfPendingEdits() async throws {
        let base = try Fixture.text()
        let pending = try Fixture.text(blocking: ["user9"])
        let remote = ScriptedMPStorageRemote(reads: [.success(try Fixture.snapshot(blocking: ["user1"]))])
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: base, pending: pending), remote: remote)
        #expect(try await sync.detect(now: Fixture.now) == .found)
        let stored = await persistence.stored
        #expect(stored.base == base)
        #expect(stored.pending == pending)
    }

    // MARK: Sync

    @Test func aSyncWithoutEditsTakesTheForumCopyAsBase() async throws {
        let remote = ScriptedMPStorageRemote(reads: [.success(try Fixture.snapshot(blocking: ["user2"]))])
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: try Fixture.text()), remote: remote)
        #expect(try await sync.sync(now: Fixture.now) == .synced(wrote: false))
        let stored = await persistence.stored
        #expect(stored.base == (try Fixture.text(blocking: ["user2"])))
        #expect(stored.lastSync == Fixture.now)
        #expect(await remote.calls == [.read(Self.post)])
    }

    @Test func pendingEditsAreWrittenOnTheStoredBaseThenCleared() async throws {
        let base = try Fixture.text()
        let pending = try Fixture.text(blocking: ["user9"])
        let remote = ScriptedMPStorageRemote(
            reads: [.success(try Fixture.snapshot(blocking: ["user2"]))],
            saves: [.success(try Fixture.saved(blocking: ["user2", "user9"]))]
        )
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: base, pending: pending), remote: remote)
        #expect(try await sync.sync(now: Fixture.now) == .synced(wrote: true))
        // The merge base is the copy the edits were made on, not the one just read (LOT-062).
        #expect(await remote.calls == [.read(Self.post), .save(ours: pending, base: base, post: Self.post)])
        let stored = await persistence.stored
        #expect(stored.pending == nil)
        #expect(stored.base == (try Fixture.text(blocking: ["user2", "user9"])))
        #expect(stored.lastSync == Fixture.now)
    }

    @Test(arguments: [
        MPStorageTransportError.network(.offline),
        .posting(.unconfirmed(.transport(.timedOut))),
        .posting(.rejected(message: nil)),
        .document(.tooLarge(byteCount: 70_000, limit: 65_536))
    ])
    func aFailedWriteKeepsTheLocalEdits(_ failure: MPStorageTransportError) async throws {
        let base = try Fixture.text()
        let pending = try Fixture.text(blocking: ["user9"])
        let remote = ScriptedMPStorageRemote(reads: [.success(try Fixture.snapshot())], saves: [.failure(failure)])
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: base, pending: pending), remote: remote)
        await #expect(throws: MPStorageSyncError.transport(failure)) { try await sync.sync(now: Fixture.now) }
        let stored = await persistence.stored
        #expect(stored.pending == pending)
        #expect(stored.base == base)
        #expect(stored.lastSync == nil)
    }

    @Test func aConcurrentWriteSeenByTheReadBackIsMergedOnceMore() async throws {
        let pending = try Fixture.text(blocking: ["user9"])
        let remote = ScriptedMPStorageRemote(
            reads: [.success(try Fixture.snapshot())],
            saves: [.failure(.notVerified(readBack: nil)), .success(try Fixture.saved(blocking: ["user8", "user9"]))]
        )
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: try Fixture.text(), pending: pending), remote: remote)
        #expect(try await sync.sync(now: Fixture.now) == .synced(wrote: true))
        #expect(await remote.calls.count == 3)
        #expect(await persistence.stored.pending == nil)
    }

    @Test func aSecondUnverifiedWriteIsReportedAndKeepsTheEdits() async throws {
        let pending = try Fixture.text(blocking: ["user9"])
        let remote = ScriptedMPStorageRemote(
            reads: [.success(try Fixture.snapshot())],
            saves: [.failure(.notVerified(readBack: nil)), .failure(.notVerified(readBack: nil))]
        )
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: try Fixture.text(), pending: pending), remote: remote)
        await #expect(throws: MPStorageSyncError.transport(.notVerified(readBack: nil))) { try await sync.sync(now: Fixture.now) }
        #expect(await remote.calls.count == 3)
        #expect(await persistence.stored.pending == pending)
    }

    @Test func anUnreadableReadBackIsNotWrittenAgain() async throws {
        let pending = try Fixture.text(blocking: ["user9"])
        let failure = MPStorageTransportError.notVerified(readBack: .network(.offline))
        let remote = ScriptedMPStorageRemote(reads: [.success(try Fixture.snapshot())], saves: [.failure(failure)])
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: try Fixture.text(), pending: pending), remote: remote)
        await #expect(throws: MPStorageSyncError.transport(failure)) { try await sync.sync(now: Fixture.now) }
        #expect(await remote.calls.count == 2)
        #expect(await persistence.stored.pending == pending)
    }

    @Test func noThreadWritesNothingAndKeepsTheEdits() async throws {
        let pending = try Fixture.text(blocking: ["user9"])
        let remote = ScriptedMPStorageRemote(finds: [.success(nil)], reads: [.failure(.notAddressed)])
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: try Fixture.text(), pending: pending), remote: remote)
        #expect(try await sync.sync(now: Fixture.now) == .noThread)
        #expect(await remote.calls == [.read(Self.post), .find])
        let stored = await persistence.stored
        #expect(stored.post == nil)
        #expect(stored.pending == pending)
    }

    @Test func aFailedReadKeepsTheThreadFoundBeforeIt() async throws {
        let remote = ScriptedMPStorageRemote(finds: [.success(42)], reads: [.failure(.network(.offline))])
        let (sync, persistence) = Self.make(remote: remote)
        await #expect(throws: MPStorageSyncError.transport(.network(.offline))) { try await sync.sync(now: Fixture.now) }
        #expect(await persistence.stored.post == 42)
    }

    @Test func anUnsavedCopyIsReported() async throws {
        let remote = ScriptedMPStorageRemote(reads: [.success(try Fixture.snapshot())])
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post), remote: remote)
        await persistence.failSaves()
        await #expect(throws: MPStorageSyncError.storage(reason: "disk full")) { try await sync.sync(now: Fixture.now) }
    }

}

// MARK: - Creation, edits and flags

extension MPStorageSyncTests {

    @Test("#1395: a creation right after a search that found nothing does not search again")
    func creationStoresTheNewThread() async throws {
        let remote = ScriptedMPStorageRemote(
            finds: [.success(nil)], creations: [.success(.created(try Fixture.snapshot(post: 42)))]
        )
        let (sync, persistence) = Self.make(remote: remote)
        #expect(try await sync.detect(now: Fixture.now) == .notFound)
        try await sync.create(now: Fixture.now.addingTimeInterval(5))
        #expect(await remote.calls == [.find, .createAfterFreshSearch])
        let stored = await persistence.stored
        #expect(stored.post == 42)
        #expect(stored.base == (try Fixture.text()))
        #expect(stored.lastSearch == nil)
        #expect(stored.lastSync == Fixture.now.addingTimeInterval(5))
    }

    @Test("#1395: a creation after a detect that hit its limit searches first")
    func creationAfterALimitSearchesFirst() async throws {
        let remote = ScriptedMPStorageRemote(
            finds: [.failure(.searchLimitReached(pages: 50))],
            creations: [.success(.created(try Fixture.snapshot(post: 42)))]
        )
        let (sync, _) = Self.make(remote: remote)
        await #expect(throws: MPStorageSyncError.transport(.searchLimitReached(pages: 50))) {
            try await sync.detect(now: Fixture.now)
        }
        try await sync.create(now: Fixture.now.addingTimeInterval(5))
        #expect(await remote.calls == [.find, .create])
    }

    @Test("#1395: the fresh-search window is 0 to 120 s after a not-found detect", arguments: [
        (0.0, true), (120.0, true), (121.0, false), (-60.0, false)
    ])
    func freshSearchWindowBounds(offset: TimeInterval, skips: Bool) async throws {
        let remote = ScriptedMPStorageRemote(
            finds: [.success(nil)], creations: [.success(.created(try Fixture.snapshot(post: 42)))]
        )
        let (sync, _) = Self.make(remote: remote)
        #expect(try await sync.detect(now: Fixture.now) == .notFound)
        try await sync.create(now: Fixture.now.addingTimeInterval(offset))
        #expect(await remote.calls == [.find, skips ? .createAfterFreshSearch : .create])
    }

    @Test("#1395: a creation with no recent search still searches first", arguments: [
        MPStorageSyncCopy(), MPStorageSyncCopy(lastSearch: MPStorageSyncFixture.now.addingTimeInterval(-3_600))
    ])
    func creationSearchesWhenNoFreshSearch(copy: MPStorageSyncCopy) async throws {
        let remote = ScriptedMPStorageRemote(creations: [.success(.created(try Fixture.snapshot(post: 42)))])
        let (sync, _) = Self.make(copy, remote: remote)
        try await sync.create(now: Fixture.now)
        #expect(await remote.calls == [.create])
    }

    @Test func creationThenWritesThePendingEdits() async throws {
        let base = try Fixture.text()
        let pending = try Fixture.text(blocking: ["user9"])
        let remote = ScriptedMPStorageRemote(
            reads: [.success(try Fixture.snapshot())],
            saves: [.success(try Fixture.saved(blocking: ["user9"]))],
            creations: [.success(.existing(try Fixture.snapshot()))]
        )
        let (sync, persistence) = Self.make(MPStorageSyncCopy(base: base, pending: pending), remote: remote)
        try await sync.create(now: Fixture.now)
        #expect(await remote.calls == [.create, .read(Self.post), .save(ours: pending, base: base, post: Self.post)])
        #expect(await persistence.stored.pending == nil)
    }

    @Test func aFailedCreationChangesNothing() async throws {
        let remote = ScriptedMPStorageRemote(creations: [.failure(.posting(.rejected(message: nil)))])
        let (sync, persistence) = Self.make(remote: remote)
        await #expect(throws: MPStorageSyncError.transport(.posting(.rejected(message: nil)))) {
            try await sync.create(now: Fixture.now)
        }
        #expect(await persistence.stored == MPStorageSyncCopy())
    }

    // MARK: Edits

    @Test func anEditIsLocalFirst() async throws {
        let remote = ScriptedMPStorageRemote()
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: try Fixture.text()), remote: remote)
        let changed = try await sync.edit(now: Fixture.now) { document, stamp in
            try document.addBlocklistEntry(username: "user9", stamp: stamp)
        }
        #expect(changed)
        #expect(await remote.calls.isEmpty)
        let pending = try MPStorageCodec.decode(try #require(await persistence.stored.pending))
        #expect(pending.data.first?.blocklist?.list.map(\.username) == ["user9"])
    }

    @Test func aSecondEditBuildsOnTheFirst() async throws {
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: try Fixture.text()), remote: ScriptedMPStorageRemote())
        for name in ["user8", "user9"] {
            _ = try await sync.edit(now: Fixture.now) { document, stamp in try document.addBlocklistEntry(username: name, stamp: stamp) }
        }
        let pending = try MPStorageCodec.decode(try #require(await persistence.stored.pending))
        #expect(pending.data.first?.blocklist?.list.map(\.username) == ["user9", "user8"])
    }

    @Test func anEditThatChangesNothingStoresNothing() async throws {
        let (sync, persistence) = Self.make(
            MPStorageSyncCopy(post: Self.post, base: try Fixture.text(blocking: ["user9"])), remote: ScriptedMPStorageRemote()
        )
        let changed = try await sync.edit(now: Fixture.now) { document, stamp in
            try document.addBlocklistEntry(username: "USER9", stamp: stamp)
        }
        #expect(!changed)
        #expect(await persistence.stored.pending == nil)
        #expect(await persistence.saveCount == 0)
    }

    @Test func anEditBeforeAnyReadIsRefused() async throws {
        let (sync, _) = Self.make(remote: ScriptedMPStorageRemote())
        await #expect(throws: MPStorageSyncError.notLoaded) {
            try await sync.edit(now: Fixture.now) { document, stamp in try document.addBlocklistEntry(username: "user9", stamp: stamp) }
        }
    }

    @Test func aRefusedEditStoresNothing() async throws {
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: try Fixture.text()), remote: ScriptedMPStorageRemote())
        do {
            _ = try await sync.edit(now: Fixture.now) { document, stamp in
                try document.addBlocklistEntry(username: "user\u{1F600}", stamp: stamp)
            }
            Issue.record("expected a refusal")
        } catch {
            guard case .document(.nonBMPCharacter) = error else {
                Issue.record("expected a non-BMP refusal, got \(error)")
                return
            }
        }
        #expect(await persistence.stored.pending == nil)
    }

    @Test func anEditWaitsForTheSyncInFlight() async throws {
        let remote = ScriptedMPStorageRemote(reads: [.success(try Fixture.snapshot(blocking: ["user2"]))])
        await remote.hold()
        let (sync, persistence) = Self.make(MPStorageSyncCopy(post: Self.post, base: try Fixture.text()), remote: remote)
        let syncing = Task { try await sync.sync(now: Fixture.now) }
        await remote.waitUntilHeld()
        let editing = Task {
            try await sync.edit(now: Fixture.now) { document, stamp in try document.addBlocklistEntry(username: "user9", stamp: stamp) }
        }
        // The edit has entered the queue behind the held sync (#1194: a signal, not a delay). Without the queue it would store
        // its edit now, then the sync would save the copy it loaded before, dropping the edit.
        var spins = 0
        while await sync.callsInFlight < 2, spins < 100_000 { spins += 1; await Task.yield() }
        #expect(await sync.callsInFlight == 2, "the edit is queued behind the sync")
        #expect(await persistence.stored.pending == nil)
        await remote.release()
        #expect(try await syncing.value == .synced(wrote: false))
        #expect(try await editing.value)
        let stored = await persistence.stored
        // Made after the sync, on the copy it read: the sync's base update cannot drop it.
        #expect(stored.base == (try Fixture.text(blocking: ["user2"])))
        let pending = try MPStorageCodec.decode(try #require(stored.pending))
        #expect(pending.data.first?.blocklist?.list.map(\.username) == ["user9", "user2"])
    }

    // MARK: Flags

    @Test func theFlagOfAThreadIsReadFromTheWritableEntry() async throws {
        let flag = MPStorageMPFlag(topic: 77, pValue: "1", href: "t123", page: 4)
        let document = try Fixture.document(flags: [flag, MPStorageMPFlag(topic: 78, page: 2)])
        #expect(MPStorageSync.flag(forThread: 77, in: document) == flag)
        #expect(MPStorageSync.flag(forThread: 79, in: document) == nil)
        let (sync, _) = Self.make(
            MPStorageSyncCopy(post: Self.post, base: try MPStorageCodec.encodeForWriting(document)), remote: ScriptedMPStorageRemote()
        )
        #expect(try await sync.document() == document)
    }

    @Test func aFlagOfAnotherVersionsEntryIsNotRead() throws {
        let document = try MPStorageCodec.decode(
            #"{"data":[{"version":"0.2","mpFlags":{"list":[{"post":77,"page":9}]}},"#
                + #"{"version":"0.1","mpFlags":{"list":[{"post":77,"page":4}]}}]}"#
        )
        #expect(MPStorageSync.flag(forThread: 77, in: document)?.page == 4)
    }
}
