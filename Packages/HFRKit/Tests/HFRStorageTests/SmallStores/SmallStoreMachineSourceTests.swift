// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Testing

/// #1539, rule of #836 (one family, one machine): a new copy of the small stores' load / version / save machine, of their
/// file persistence or of the account-key refusal is caught here, as the next guard is written once in `SmallStoreState`.
@Suite struct SmallStoreMachineSourceTests {
    private static let sources = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Sources/HFRStorage", directoryHint: .isDirectory)

    private func swiftFiles(excluding excluded: [String]) throws -> [(name: String, text: String)] {
        let enumerator = try #require(FileManager.default.enumerator(at: Self.sources, includingPropertiesForKeys: nil))
        return try enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }.compactMap { url in
            let name = String(url.path(percentEncoded: false).dropFirst(Self.sources.path(percentEncoded: false).count))
            guard !excluded.contains(where: { name.contains($0) }) else { return nil }
            return (name, try String(contentsOf: url, encoding: .utf8))
        }
    }

    /// `DraftStore` keeps its own machine (it moves a newer or undecodable file aside and starts empty).
    @Test func noLoadAndVersionMachineOutsideSmallStoreState() throws {
        let files = try swiftFiles(excluding: ["SmallStoreState.swift", "FileSmallStorePersistence.swift", "Drafts/"])
        #expect(files.count > 20)
        for file in files {
            #expect(!file.text.contains("persistence.load()"), "\(file.name) reads a persistence by hand: use SmallStoreState")
            #expect(!file.text.contains("invalid version"), "\(file.name) refuses a version by hand: use SmallStoreState")
        }
    }

    /// `FileCredentialStore` is no small store (credentials, not a store document) and keeps its own file rules.
    @Test func noFilePersistenceOrErrorTypeCopiedPerStore() throws {
        for file in try swiftFiles(excluding: ["Drafts/", "FileSmallStorePersistence.swift", "Accounts/FileCredentialStore.swift"]) {
            #expect(!file.text.contains("moveItem(at: fileURL"), "\(file.name) quarantines a file by hand: use FileSmallStorePersistence")
            #expect(!file.text.contains("PseudoListError") && !file.text.contains("ReadingPositionError"), "\(file.name)")
        }
    }

    @Test func theEmptyAccountRefusalIsWrittenOnce() throws {
        for file in try swiftFiles(excluding: ["Drafts/", "AccountKey.swift"]) {
            #expect(!file.text.contains("guard !key.isEmpty else { throw"), "\(file.name): call AccountKey.forWriting")
        }
    }
}
