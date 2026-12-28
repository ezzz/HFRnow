// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Synchronization
import Testing
@testable import HFRStorage

/// Upload history: legacy `rehostImagesSwiftUI.json` rules (newest at the top, removal by identity, no limit).
@Suite struct RehostUploadHistoryStoreTests {
    private static func image(_ name: String, at seconds: Double) throws -> RehostedImage {
        RehostedImage(
            fullURL: try #require(URL(string: "https://img.example/\(name).png")),
            miniURL: URL(string: "https://img.example/\(name).th.png"),
            width: 800,
            height: 600,
            uploadedAt: SmallStoreTestSupport.date(seconds)
        )
    }

    @Test func theLastImageAddedComesFirst() async throws {
        let store = RehostUploadHistoryStore(persistence: InMemorySmallStorePersistence())
        let first = try Self.image("one", at: 1)
        let second = try Self.image("two", at: 2)
        #expect(try await store.add(first))
        #expect(try await store.add(second))
        #expect(await store.images() == [second, first])
    }

    @Test func theSameImageIsNotAddedTwiceButAnotherUploadOfItIs() async throws {
        let persistence = FailingSmallStorePersistence<RehostUploadHistoryDocument>()
        let store = RehostUploadHistoryStore(persistence: persistence)
        let image = try Self.image("one", at: 1)
        try await store.add(image)
        #expect(try await !store.add(image))
        #expect(persistence.saveCount == 1)
        #expect(try await store.add(Self.image("one", at: 2)))
        #expect(await store.images().count == 2)
    }

    @Test func removalIsByIdentity() async throws {
        let store = RehostUploadHistoryStore(persistence: InMemorySmallStorePersistence())
        let first = try Self.image("one", at: 1)
        let again = try Self.image("one", at: 2)
        try await store.add(first)
        try await store.add(again)
        #expect(try await store.remove(id: first.id))
        #expect(await store.images() == [again])
        #expect(try await !store.remove(id: first.id))
    }

    @Test func anIdentityReadAfterARelaunchStillRemovesTheImage() async throws {
        let directory = try SmallStoreTestSupport.makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "uploads.json")
        let image = RehostedImage(
            fullURL: try #require(URL(string: "https://img.example/one.png")),
            uploadedAt: Date(timeIntervalSinceReferenceDate: 815_000_000.987_654_3)
        )
        try await RehostUploadHistoryStore(persistence: FileSmallStorePersistence(fileURL: file)).add(image)
        let reopened = RehostUploadHistoryStore(persistence: FileSmallStorePersistence(fileURL: file))
        #expect(await reopened.images().map(\.id) == [image.id])
        #expect(try await reopened.remove(id: image.id))
        #expect(await RehostUploadHistoryStore(persistence: FileSmallStorePersistence(fileURL: file)).images().isEmpty)
    }

    @Test func removalRemovesEveryEntryWithThatIdentity() async throws {
        let image = try Self.image("one", at: 1)
        let other = try Self.image("two", at: 2)
        let persistence = InMemorySmallStorePersistence(RehostUploadHistoryDocument(images: [image, other, image]))
        let store = RehostUploadHistoryStore(persistence: persistence)
        #expect(try await store.remove(id: image.id))
        #expect(await store.images() == [other])
        #expect(try await store.add(image))
    }

    // MARK: Removals (#966)

    @Test func aRemovalIsRememberedWithItsDate() async throws {
        let persistence = FailingSmallStorePersistence<RehostUploadHistoryDocument>()
        let store = RehostUploadHistoryStore(persistence: persistence, clock: { SmallStoreTestSupport.date(50) })
        let image = try Self.image("one", at: 1)
        try await store.add(image)
        try await store.remove(id: image.id)
        #expect(persistence.saved?.removals == [RehostUploadRemoval(id: image.id, removedAt: SmallStoreTestSupport.date(50))])
        // Nothing removed, nothing remembered.
        #expect(try await !store.remove(id: "unknown"))
        #expect(persistence.saved?.removals.count == 1)
    }

    /// An id removed again keeps one removal, the newest, even when the clock moved back since the stored one.
    @Test func anIdRemovedAgainKeepsItsNewestDate() async throws {
        let image = try Self.image("one", at: 1)
        let stored = RehostUploadRemoval(id: image.id, removedAt: SmallStoreTestSupport.date(90))
        let persistence = FailingSmallStorePersistence(RehostUploadHistoryDocument(images: [image], removals: [stored]))
        let store = RehostUploadHistoryStore(persistence: persistence, clock: { SmallStoreTestSupport.date(50) })
        #expect(try await store.remove(id: image.id))
        #expect(persistence.saved?.removals == [stored])
    }

    @Test func onlyTheNewestRemovalsAreKept() async throws {
        let count = RehostUploadHistoryDocument.removalsLimit + 1
        let images = try (1...count).map { try Self.image("n\($0)", at: Double($0)) }
        let dates = Mutex(0.0)
        let persistence = FailingSmallStorePersistence(RehostUploadHistoryDocument(images: images))
        let store = RehostUploadHistoryStore(persistence: persistence) {
            SmallStoreTestSupport.date(dates.withLock { $0 += 1; return $0 })
        }
        for image in images { try await store.remove(id: image.id) }
        #expect(await store.images().isEmpty)
        #expect(persistence.saved?.removals.map(\.id) == images.dropFirst().reversed().map(\.id))
    }

    /// The document as a build before #966 declared it.
    private struct DocumentBefore966: Codable {
        var version: Int
        var images: [RehostedImage]
    }

    @Test func aFileWrittenBeforeRemovalsReadsAndOneWithRemovalsStaysReadableByAnOlderBuild() throws {
        let image = try Self.image("one", at: 1)
        let before = try JSONEncoder().encode(DocumentBefore966(version: 1, images: [image]))
        let read = try JSONDecoder().decode(RehostUploadHistoryDocument.self, from: before)
        #expect(read == RehostUploadHistoryDocument(images: [image]))
        // Without removals, written exactly as before.
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(try encoder.encode(read) == encoder.encode(DocumentBefore966(version: 1, images: [image])))

        let withRemovals = RehostUploadHistoryDocument(
            images: [image], removals: [RehostUploadRemoval(id: "gone", removedAt: SmallStoreTestSupport.date(2))]
        )
        let older = try JSONDecoder().decode(DocumentBefore966.self, from: JSONEncoder().encode(withRemovals))
        #expect(older.images == [image])
        #expect(older.version == RehostUploadHistoryDocument.currentVersion)
    }
}
