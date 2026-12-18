// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// JSON file persistence with atomic writes, for any small store's document.
///
/// The file's form comes from `Document.fileFormat`. The default keeps `JSONEncoder`'s date form (seconds since 2001),
/// which reads back the exact same `Date`: seconds since 1970 shifts the low bits, which would change
/// `RehostedImage.id` after a relaunch. Legacy wrote `smileySearchHistory_v1` and `rehostImagesSwiftUI.json` with it.
public struct FileSmallStorePersistence<Document: SmallStoreDocument>: SmallStorePersistence {
    private let fileURL: URL

    /// Creates a persistence over `fileURL`; the parent directory is created on first save.
    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// The file unreadable data is moved to.
    public var quarantineURL: URL {
        fileURL.appendingPathExtension("corrupt")
    }

    public func load() throws -> Document? {
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return nil }
        let data = try Data(contentsOf: fileURL)
        // The version first: a newer format may not decode as this one, and must still be reported as newer.
        let version = try StoredVersion.read(data)
        guard version <= Document.currentVersion else { throw SmallStoreError.unsupportedVersion(version) }
        guard version >= 1 else { throw SmallStoreError.loadFailed(reason: "invalid version \(version)") }
        return try Document.fileFormat.makeDecoder().decode(Document.self, from: data)
    }

    public func save(_ document: Document) throws {
        let data = try Document.fileFormat.makeEncoder().encode(document)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
    }

    public func quarantineUnreadableData() throws {
        let manager = FileManager.default
        guard manager.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return }
        if manager.fileExists(atPath: quarantineURL.path(percentEncoded: false)) {
            // Never delete the earlier backup: keep it under a unique name.
            try manager.moveItem(at: quarantineURL, to: quarantineURL.appendingPathExtension(UUID().uuidString))
        }
        try manager.moveItem(at: fileURL, to: quarantineURL)
    }
}
