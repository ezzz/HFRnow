// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

/// What the upload history persists: device-wide, personal data (ADR 0013 §1). The removals were kept for an iCloud copy
/// (ADR 0013 Amendment 4, #966) whose sync went with #1949; the format keeps them.
public struct RehostUploadHistoryDocument: SmallStoreDocument {
    /// Format version written by this code.
    public static let currentVersion = 1
    /// The number of removals kept, the newest (ADR 0013 Amendment 4).
    public static let removalsLimit = 100
    /// An empty history.
    public static var empty: Self { Self() }

    /// Format version.
    public var version: Int
    /// The uploaded images, the last one added first.
    public var images: [RehostedImage]
    /// The newest removals, newest first (#966); a build before it neither reads nor writes them.
    public var removals: [RehostUploadRemoval]

    /// Creates a document.
    public init(version: Int = Self.currentVersion, images: [RehostedImage] = [], removals: [RehostUploadRemoval] = []) {
        self.version = version
        self.images = images
        self.removals = removals
    }

    private enum CodingKeys: String, CodingKey {
        case version, images, removals
    }

    /// Decodes a document; `removals`, added by #966 without a version change, reads as empty when missing.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        images = try container.decode([RehostedImage].self, forKey: .images)
        removals = try container.decodeIfPresent([RehostUploadRemoval].self, forKey: .removals) ?? []
    }

    /// Encodes a document; an empty `removals` is left out, so a history without removals is written as before #966.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(images, forKey: .images)
        if !removals.isEmpty { try container.encode(removals, forKey: .removals) }
    }

    /// The document once `removal` is remembered (#966): every removed id left out, one removal per id (the newest date),
    /// newest first, capped to `removalsLimit`.
    func remembering(_ removal: RehostUploadRemoval) -> Self {
        var newest: [String: Date] = [:]
        for removal in removals + [removal] {
            newest[removal.id] = max(newest[removal.id] ?? removal.removedAt, removal.removedAt)
        }
        var document = self
        document.removals = newest.map { RehostUploadRemoval(id: $0.key, removedAt: $0.value) }
            .sorted { ($0.removedAt, $1.id) > ($1.removedAt, $0.id) }
        document.removals = Array(document.removals.prefix(Self.removalsLimit))
        document.images.removeAll { newest[$0.id] != nil }
        return document
    }
}
