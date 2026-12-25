// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Testing
@testable import HFRStorage

/// The device copies of the accounts' MPStorage documents (LOT-130).
@Suite struct MPStorageCopyStoreTests {
    static let copy = MPStorageCopy(
        post: 42, base: #"{"data":[]}"#, pending: nil, lastSync: Date(timeIntervalSince1970: 1_800_000_000)
    )

    @Test func copiesArePerAccountKey() async throws {
        let persistence = InMemorySmallStorePersistence<MPStorageCopyDocument>()
        let store = MPStorageCopyStore(persistence: persistence)
        #expect(await store.copy(for: "Alice") == MPStorageCopy())
        try await store.save(Self.copy, for: "Al\u{200B}ice")
        #expect(await store.copy(for: "ALICE") == Self.copy)
        #expect(await store.copy(for: "Bob") == MPStorageCopy())
        #expect(persistence.document?.accounts.keys.sorted() == ["alice"])
    }

    @Test func anEmptyAccountIsRefused() async {
        let store = MPStorageCopyStore(persistence: InMemorySmallStorePersistence<MPStorageCopyDocument>())
        await #expect(throws: SmallStoreError.emptyAccount) { try await store.save(Self.copy, for: "") }
    }

    @Test func aNewerFileIsNeverSavedOver() async {
        let newer = MPStorageCopyDocument(version: 2, accounts: ["alice": Self.copy])
        let persistence = InMemorySmallStorePersistence(newer)
        let store = MPStorageCopyStore(persistence: persistence)
        #expect(await store.copy(for: "Alice") == nil)
        #expect(await store.loadFailure() == .unsupportedVersion(2))
        await #expect(throws: SmallStoreError.unsupportedVersion(2)) { try await store.save(MPStorageCopy(), for: "Alice") }
        #expect(persistence.document == newer)
    }

    /// #1182: the way out of an unreadable file: the bytes are set aside as `.corrupt`, never deleted, and the store starts empty
    /// and writable.
    @Test func discardingUnreadableDataKeepsItAsideAndMakesTheStoreWritable() async throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "MPStorageCopyStoreTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "copies.json")
        let garbage = Data("not json".utf8)
        try garbage.write(to: url)
        let persistence = FileSmallStorePersistence<MPStorageCopyDocument>(fileURL: url)
        let store = MPStorageCopyStore(persistence: persistence)
        #expect(await store.loadFailure() != nil)
        try await store.discardUnreadableData()
        #expect(await store.loadFailure() == nil)
        #expect(await store.copy(for: "Alice") == MPStorageCopy())
        try await store.save(Self.copy, for: "Alice")
        #expect(try Data(contentsOf: persistence.quarantineURL) == garbage)
        // A usable store is left alone.
        try await store.discardUnreadableData()
        #expect(await store.copy(for: "alice") == Self.copy)
    }

    /// The file as builds before #2035 read and write it.
    private struct EarlierCopy: Codable, Equatable {
        var post: Int?
        var base: String?
        var pending: String?
        var lastSync: Date?
        var lastSearch: Date?
    }

    /// `basePost` came without a new format version: a file without it reads, and an earlier build reads one with it (#2035).
    @Test func theThreadOfTheBaseIsReadByEarlierAndLaterBuilds() throws {
        let earlier = EarlierCopy(post: 42, base: "b", pending: "p")
        #expect(try JSONDecoder().decode(MPStorageCopy.self, from: JSONEncoder().encode(earlier)) == MPStorageCopy(
            post: 42, base: "b", pending: "p"
        ))
        let later = MPStorageCopy(post: 42, base: "b", basePost: 7, pending: "p")
        #expect(try JSONDecoder().decode(MPStorageCopy.self, from: JSONEncoder().encode(later)) == later)
        #expect(try JSONDecoder().decode(EarlierCopy.self, from: JSONEncoder().encode(later)) == earlier)
        #expect(MPStorageCopyDocument.currentVersion == 1, "a new version would make an earlier build refuse the whole file")
    }

    @Test func theFileRoundTrips() async throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "MPStorageCopyStoreTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "copies.json")
        try await MPStorageCopyStore(persistence: FileSmallStorePersistence(fileURL: url)).save(Self.copy, for: "Alice")
        #expect(await MPStorageCopyStore(persistence: FileSmallStorePersistence(fileURL: url)).copy(for: "alice") == Self.copy)
    }
}
