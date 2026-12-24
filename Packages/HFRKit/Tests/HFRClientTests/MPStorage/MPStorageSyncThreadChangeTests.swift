import Foundation
import HFRModels
import Testing
@testable import HFRClient

/// #2035: a new or another storage thread is never merged against the document read from the previous one: every item the new one
/// lacks would read as deleted on the forum. What the device holds is added to it instead.
struct MPStorageSyncThreadChangeTests {
    typealias Fixture = MPStorageSyncFixture
    private static let old = MPStorageCapture.post

    /// The device's document: blocked pseudos, a bookmark and a flag.
    private static func text(blocking names: [String]) throws -> String {
        var document = try Fixture.document(blocking: names, flags: [MPStorageMPFlag(topic: 77, href: "t123", page: 4)])
        let bookmark = MPStorageBookmark(
            topic: 5, category: "13", numreponse: 6, author: "user1", label: "Label", createdAt: Fixture.now
        )
        _ = try document.addBookmark(bookmark, stamp: Fixture.stamp)
        return try MPStorageCodec.encodeForWriting(document)
    }

    /// The document the real merge writes over an empty (or `theirs`) thread, for the copy the loop stored.
    private static func written(_ copy: MPStorageSyncCopy, over theirs: MPStorageDocument) throws -> MPStorageDocument {
        let base = try copy.base.map(MPStorageCodec.decode)
        let ours = try MPStorageCodec.decode(try #require(copy.pending))
        return try MPStorageMerge.merge(base: base, ours: ours, theirs: theirs, stamp: Fixture.stamp).document
    }

    private static func expectEverything(_ document: MPStorageDocument, blocking names: Set<String>) {
        let entry = document.data.first
        #expect(Set(entry?.blocklist?.list.map(\.username) ?? []) == names)
        #expect(entry?.bookmarks?.list.map(\.numreponse) == [6])
        #expect(entry?.mpFlags?.list.map(\.topic) == [77])
    }

    /// The reviewer's case: `[A, B]` on the device and in the deleted thread, `C` waiting; and the same with nothing waiting.
    @Test(arguments: [true, false])
    func aCreatedThreadTakesWhatTheDeviceHolds(hasEdit: Bool) async throws {
        let base = try Self.text(blocking: ["userA", "userB"])
        let pending = hasEdit ? try Self.text(blocking: ["userA", "userB", "userC"]) : nil
        let remote = ScriptedMPStorageRemote(
            finds: [.success(nil)], reads: [.failure(.notAddressed)],
            creations: [.success(.created(try Fixture.snapshot(post: 42)))]
        )
        let (sync, persistence) = MPStorageSyncTests.make(
            MPStorageSyncCopy(post: Self.old, base: base, pending: pending), remote: remote
        )
        #expect(try await sync.sync(now: Fixture.now) == .noThread)
        #expect(await persistence.stored.currentText == pending ?? base, "still shown while the question waits")
        #expect(try await sync.create(now: Fixture.now), "the device's document waits for a sync")
        let stored = await persistence.stored
        #expect(stored.post == 42 && stored.base == nil && stored.pending == pending ?? base)
        let names: Set<String> = hasEdit ? ["userA", "userB", "userC"] : ["userA", "userB"]
        Self.expectEverything(try Self.written(stored, over: try Fixture.document()), blocking: names)
    }

    /// The sync path: the thread the list shows is another one, with its own document.
    @Test(arguments: [true, false])
    func anotherThreadIsMergedWithoutTheOldBase(hasEdit: Bool) async throws {
        let base = try Self.text(blocking: ["userA", "userB"])
        let pending = hasEdit ? try Self.text(blocking: ["userA", "userB", "userC"]) : nil
        let ours = pending ?? base
        let remote = ScriptedMPStorageRemote(
            finds: [.success(42)], reads: [.failure(.notAddressed), .success(try Fixture.snapshot(blocking: ["userD"], post: 42))],
            saves: [.success(try Fixture.saved(blocking: ["userD"]))]
        )
        let (sync, _) = MPStorageSyncTests.make(MPStorageSyncCopy(post: Self.old, base: base, pending: pending), remote: remote)
        #expect(try await sync.sync(now: Fixture.now) == .synced(wrote: true))
        #expect(await remote.calls == [.read(Self.old), .find, .read(42), .save(ours: ours, base: nil, post: 42)])
        let copy = MPStorageSyncCopy(post: 42, pending: ours)
        let names: Set<String> = hasEdit ? ["userA", "userB", "userC", "userD"] : ["userA", "userB", "userD"]
        Self.expectEverything(try Self.written(copy, over: try Fixture.document(blocking: ["userD"])), blocking: names)
    }

    /// The new thread's id is kept after a read that failed, without the old thread's base: the next sync must not merge against it.
    @Test func aFailedReadOfTheNewThreadDoesNotKeepTheOldBase() async throws {
        let base = try Self.text(blocking: ["userA"])
        let remote = ScriptedMPStorageRemote(
            finds: [.success(42)], reads: [.failure(.notAddressed), .failure(.network(.offline))]
        )
        let (sync, persistence) = MPStorageSyncTests.make(MPStorageSyncCopy(post: Self.old, base: base), remote: remote)
        await #expect(throws: MPStorageSyncError.transport(.network(.offline))) { try await sync.sync(now: Fixture.now) }
        #expect(await persistence.stored == MPStorageSyncCopy(post: 42, pending: base))
    }

    /// The same thread keeps its base: found again by the search, or after a search that failed.
    @Test func theSameThreadKeepsItsBase() async throws {
        let base = try Fixture.text(blocking: ["userA"])
        let pending = try Fixture.text(blocking: ["userA", "userC"])
        let copy = MPStorageSyncCopy(post: Self.old, base: base, pending: pending)
        let remote = ScriptedMPStorageRemote(
            finds: [.failure(.network(.offline)), .success(Self.old)],
            reads: [.failure(.notAddressed), .failure(.notAddressed), .success(try Fixture.snapshot(blocking: ["userA"]))],
            saves: [.success(try Fixture.saved(blocking: ["userA", "userC"]))]
        )
        let (sync, persistence) = MPStorageSyncTests.make(copy, remote: remote)
        await #expect(throws: MPStorageSyncError.transport(.network(.offline))) { try await sync.sync(now: Fixture.now) }
        #expect(await persistence.stored == copy)
        #expect(try await sync.sync(now: Fixture.now) == .synced(wrote: true))
        #expect(await remote.calls.last == .save(ours: pending, base: base, post: Self.old))
    }

    /// Only the creation is `create`'s: the write that follows is `sync`'s, and its failure leaves the thread and the edits.
    @Test func aWriteThatFailsAfterTheCreationKeepsTheThreadAndTheEdits() async throws {
        let pending = try Fixture.text(blocking: ["userC"])
        let remote = ScriptedMPStorageRemote(
            reads: [.success(try Fixture.snapshot(post: 42))], saves: [.failure(.network(.offline))],
            creations: [.success(.created(try Fixture.snapshot(post: 42)))]
        )
        let (sync, persistence) = MPStorageSyncTests.make(MPStorageSyncCopy(pending: pending), remote: remote)
        #expect(try await sync.create(now: Fixture.now))
        #expect(await remote.calls == [.create])
        await #expect(throws: MPStorageSyncError.transport(.network(.offline))) { try await sync.sync(now: Fixture.now) }
        let stored = await persistence.stored
        #expect(stored.post == 42 && stored.pending == pending)
    }

    /// A stored text that is no document is not turned into edits: they could never be written.
    @Test func anUnreadableBaseIsDropped() async throws {
        let remote = ScriptedMPStorageRemote(creations: [.success(.created(try Fixture.snapshot(post: 42)))])
        let (sync, persistence) = MPStorageSyncTests.make(MPStorageSyncCopy(base: "broken"), remote: remote)
        #expect(try await !sync.create(now: Fixture.now))
        #expect(await persistence.stored.base == (try Fixture.text()))
    }
}
