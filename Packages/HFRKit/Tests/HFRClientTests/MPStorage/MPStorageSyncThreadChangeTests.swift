// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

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
        let base = try copy.basePost == copy.post ? copy.base.map(MPStorageCodec.decode) : nil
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
        #expect(stored.post == 42 && stored.basePost == Self.old && stored.pending == pending ?? base)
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

    /// The new thread's id is kept after a read that failed, and the base stays the old thread's: the next sync does not merge against it,
    /// unless the old thread is the one found then.
    @Test(arguments: [true, false])
    func aFailedReadOfTheNewThreadRemembersWhoseBaseItIs(comesBack: Bool) async throws {
        let base = try Self.text(blocking: ["userA"])
        let remote = ScriptedMPStorageRemote(
            finds: [.success(42), .success(Self.old)],
            reads: [.failure(.notAddressed), .failure(.network(.offline))]
                + (comesBack ? [.failure(.notAddressed)] : []) + [.success(try Fixture.snapshot(post: comesBack ? Self.old : 42))],
            saves: [.success(try Fixture.saved(blocking: ["userA"]))]
        )
        let (sync, persistence) = MPStorageSyncTests.make(MPStorageSyncCopy(post: Self.old, base: base), remote: remote)
        await #expect(throws: MPStorageSyncError.transport(.network(.offline))) { try await sync.sync(now: Fixture.now) }
        #expect(await persistence.stored == MPStorageSyncCopy(post: 42, base: base, basePost: Self.old, pending: base))
        #expect(try await sync.sync(now: Fixture.now) == .synced(wrote: true))
        let written = comesBack ? Self.old : 42
        #expect(await remote.calls.last == .save(ours: base, base: comesBack ? base : nil, post: written))
        #expect(await persistence.stored.basePost == written)
    }

    /// The same thread keeps its base: found again by the search, or after a search that failed.
    @Test func theSameThreadKeepsItsBase() async throws {
        let base = try Fixture.text(blocking: ["userA"])
        let pending = try Fixture.text(blocking: ["userA", "userC"])
        let copy = MPStorageSyncCopy(post: Self.old, base: base, basePost: Self.old, pending: pending)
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

/// The same thread, missed once: its base serves again, so what was removed meanwhile, on either side, does not come back.
extension MPStorageSyncThreadChangeTests {
    /// How the thread is found again: by a sync, by the switch-on's search, or by the creation's own search after « OK ».
    enum Way: CaseIterable { case sync, detect, create }

    private static func missed(holding names: [String]) throws -> ScriptedMPStorageRemote {
        let found = try Fixture.snapshot(blocking: names)
        return ScriptedMPStorageRemote(
            finds: [.success(nil), .success(old)], reads: [.failure(.notAddressed), .success(found), .success(found)],
            saves: [.success(try Fixture.saved(blocking: names))], creations: [.success(.existing(found))]
        )
    }

    private static func findAgain(_ sync: MPStorageSync, way: Way) async throws {
        switch way {
        case .sync: break
        case .detect: #expect(try await sync.detect(now: Fixture.now) == .found)
        case .create: _ = try await sync.create(now: Fixture.now)
        }
        _ = try await sync.sync(now: Fixture.now)
    }

    /// Removed by another device: nothing waits here, the forum's copy is taken as it is and nothing is written.
    @Test(arguments: Way.allCases)
    func whatAnotherDeviceRemovedStaysRemoved(way: Way) async throws {
        let copy = MPStorageSyncCopy(post: Self.old, base: try Self.text(blocking: ["userA", "userB"]))
        let remote = try Self.missed(holding: ["userA"])
        let (sync, persistence) = MPStorageSyncTests.make(copy, remote: remote)
        #expect(try await sync.sync(now: Fixture.now) == .noThread)
        #expect(await persistence.stored.post == nil)
        #expect(await persistence.stored.basePost == Self.old)
        try await Self.findAgain(sync, way: way)
        let stored = await persistence.stored
        #expect(stored.base == (try Fixture.text(blocking: ["userA"])) && stored.pending == nil && stored.basePost == Self.old)
        #expect(await !remote.calls.contains { if case .save = $0 { true } else { false } })
    }

    /// Removed here while the thread was missed, after a relaunch or not: the write says so with the thread's own base.
    @Test(arguments: Way.allCases, [true, false])
    func whatThisDeviceRemovedStaysRemoved(way: Way, relaunched: Bool) async throws {
        let base = try Self.text(blocking: ["userA"])
        let copy = MPStorageSyncCopy(post: Self.old, base: base)
        let remote = try Self.missed(holding: ["userA"])
        var (sync, persistence) = MPStorageSyncTests.make(copy, remote: remote)
        #expect(try await sync.sync(now: Fixture.now) == .noThread)
        let bookmark = try #require(try MPStorageCodec.decode(base).data.first?.bookmarks?.list.first)
        #expect(try await sync.edit(now: Fixture.now) { document, stamp in try document.removeBookmark(id: bookmark.id, stamp: stamp) })
        let pending = try #require(await persistence.stored.pending)
        if relaunched { sync = MPStorageSync(remote: remote, persistence: persistence) }
        try await Self.findAgain(sync, way: way)
        #expect(await remote.calls.contains(.save(ours: pending, base: base, post: Self.old)))
        let merged = try MPStorageMerge.merge(
            base: MPStorageCodec.decode(base), ours: MPStorageCodec.decode(pending), theirs: MPStorageCodec.decode(base),
            stamp: Fixture.stamp
        ).document
        #expect(merged.data.first?.bookmarks?.list.isEmpty == true)
    }

    /// Missed, then another thread, existing or created: the base is not its own.
    @Test(arguments: [true, false])
    func anotherThreadAfterAMissHasNoBase(isCreated: Bool) async throws {
        let base = try Self.text(blocking: ["userA", "userB"])
        let other = try Fixture.snapshot(blocking: isCreated ? [] : ["userD"], post: 42)
        let remote = ScriptedMPStorageRemote(
            finds: [.success(nil), .success(42)], reads: [.failure(.notAddressed), .success(other)],
            saves: [.success(try Fixture.saved(blocking: []))], creations: [.success(.created(other))]
        )
        let (sync, _) = MPStorageSyncTests.make(MPStorageSyncCopy(post: Self.old, base: base), remote: remote)
        #expect(try await sync.sync(now: Fixture.now) == .noThread)
        if isCreated { #expect(try await sync.create(now: Fixture.now)) }
        #expect(try await sync.sync(now: Fixture.now) == .synced(wrote: true))
        #expect(await remote.calls.last == .save(ours: base, base: nil, post: 42))
    }

    /// A copy an earlier build stored: its base is the thread it names. Without one (that build had missed it), nobody can tell: both
    /// sides are kept.
    @Test(arguments: [true, false])
    func aCopyOfAnEarlierBuildReadsSafely(namesItsThread: Bool) async throws {
        let base = try Fixture.text(blocking: ["userA"])
        let pending = try Fixture.text()
        let remote = ScriptedMPStorageRemote(
            finds: [.success(Self.old)], reads: [.success(try Fixture.snapshot(blocking: ["userA"]))],
            saves: [.success(try Fixture.saved(blocking: []))]
        )
        let copy = MPStorageSyncCopy(post: namesItsThread ? Self.old : nil, base: base, pending: pending)
        let (sync, persistence) = MPStorageSyncTests.make(copy, remote: remote)
        #expect(try await sync.sync(now: Fixture.now) == .synced(wrote: true))
        #expect(await remote.calls.last == .save(ours: pending, base: namesItsThread ? base : nil, post: Self.old))
        #expect(await persistence.stored.basePost == Self.old)
    }
}
