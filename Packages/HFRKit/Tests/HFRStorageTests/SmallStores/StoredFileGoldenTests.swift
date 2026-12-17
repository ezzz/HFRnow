// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRStorage

/// #1539: the pseudo lists and the reading positions run on the shared small-store machine; a file written before that
/// (bytes captured from the code of `ec3cb262`, test data only) must read back and re-save identically, whatever the store.
@Suite struct StoredFileGoldenTests {
    private static let pseudoLists = """
    {
      "allowlist" : [
        {
          "alias" : "",
          "mode" : 0,
          "word" : "Ami"
        }
      ],
      "blocklists" : {
        "me" : [
          {
            "alias" : "",
            "mode" : 0,
            "word" : "Spammer"
          },
          {
            "alias" : "",
            "mode" : 0,
            "word" : "Autre"
          }
        ]
      },
      "version" : 1
    }
    """

    private static let positions = #"{"accounts":{"me":[{"position":{"messageNumber":74291034,"offset":120,"page":3,"#
        + #""updatedAt":1700000000.5},"topic":{"category":"13","topic":28563}},"#
        + #"{"position":{"page":1,"updatedAt":1700000100},"topic":{"category":"prive","topic":42}}]},"version":1}"#

    private func makeFile(_ content: String) throws -> (URL, URL) {
        let directory = URL.temporaryDirectory.appending(path: "Golden-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: "stored.json")
        try Data(content.utf8).write(to: file)
        return (directory, file)
    }

    @Test func aPseudoListFileReadsAndReSavesIdentically() async throws {
        let (directory, file) = try makeFile(Self.pseudoLists)
        defer { try? FileManager.default.removeItem(at: directory) }
        let persistence = FilePseudoListPersistence(fileURL: file)
        let store = PseudoListStore(persistence: persistence)
        #expect(await store.blocklist(for: "Me").map(\.pseudo) == ["Spammer", "Autre"])
        #expect(await store.allowlist().map(\.pseudo) == ["Ami"])
        try persistence.save(#require(try persistence.load()))
        #expect(try Data(contentsOf: file) == Data(Self.pseudoLists.utf8))
    }

    @Test func aPositionsFileReadsAndReSavesIdentically() async throws {
        let (directory, file) = try makeFile(Self.positions)
        defer { try? FileManager.default.removeItem(at: directory) }
        let persistence = FileReadingPositionPersistence(fileURL: file)
        let store = ReadingPositionStore(persistence: persistence)
        let topic = TopicID(category: .forum(13), topic: 28563)
        #expect(await store.position(of: topic, account: "me")?.updatedAt == Date(timeIntervalSince1970: 1_700_000_000.5))
        #expect(await store.position(of: topic, account: "me")?.messageNumber == 74_291_034)
        try persistence.save(#require(try persistence.load()))
        #expect(try Data(contentsOf: file) == Data(Self.positions.utf8))
    }

    @Test func aStoreWriteKeepsTheSameFileForm() async throws {
        let (directory, file) = try makeFile(Self.pseudoLists)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PseudoListStore(persistence: FilePseudoListPersistence(fileURL: file))
        try await store.block("Nouveau", account: "Me")
        try await store.unblock("Nouveau", account: "Me")
        #expect(try Data(contentsOf: file) == Data(Self.pseudoLists.utf8))
    }
}
