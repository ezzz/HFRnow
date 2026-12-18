// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// JSON file persistence with atomic writes.
public struct FileDraftPersistence: DraftPersistence {
    private let fileURL: URL

    /// Creates a persistence over `fileURL`; the parent directory is created on first save.
    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// The file undecodable data is moved to.
    public var quarantineURL: URL {
        fileURL.appendingPathExtension("corrupt")
    }

    public func load() throws -> DraftDocument? {
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return nil }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder.drafts.decode(DraftDocument.self, from: data)
    }

    public func save(_ document: DraftDocument) throws {
        let data = try JSONEncoder.drafts.encode(document)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
    }

    public func quarantineUnreadableData() throws {
        let manager = FileManager.default
        guard manager.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return }
        try keepEarlierQuarantine()
        try manager.moveItem(at: fileURL, to: quarantineURL)
    }

    public func backUpUnreadableData() throws {
        let manager = FileManager.default
        guard manager.fileExists(atPath: fileURL.path(percentEncoded: false)) else { return }
        // Already copied by a load whose write-back then failed (or a crash between the two): one copy is enough.
        if manager.contentsEqual(atPath: fileURL.path(percentEncoded: false), andPath: quarantineURL.path(percentEncoded: false)) {
            return
        }
        try keepEarlierQuarantine()
        try manager.copyItem(at: fileURL, to: quarantineURL)
    }

    /// Never deletes an earlier backup: keeps it under a unique name.
    private func keepEarlierQuarantine() throws {
        let manager = FileManager.default
        guard manager.fileExists(atPath: quarantineURL.path(percentEncoded: false)) else { return }
        try manager.moveItem(at: quarantineURL, to: quarantineURL.appendingPathExtension(UUID().uuidString))
    }
}

extension JSONEncoder {
    /// Encoder of the draft file: stable key order, ISO 8601 dates.
    fileprivate static var drafts: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    /// Decoder of the draft file.
    fileprivate static var drafts: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
