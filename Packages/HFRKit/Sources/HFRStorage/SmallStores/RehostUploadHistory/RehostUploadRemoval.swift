// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// An upload removed from the history (#966): a tombstone, part of the stored format (ADR 0013 Amendment 4). The iCloud merge
/// it served went with #1949 and #2069; nothing else reads it.
public struct RehostUploadRemoval: Sendable, Hashable, Codable {
    /// The `RehostedImage.id` of the removed upload.
    public var id: String
    /// When it was removed; the newest removals are the ones kept.
    public var removedAt: Date

    /// Creates a removal.
    public init(id: String, removedAt: Date) {
        self.id = id
        self.removedAt = removedAt
    }
}
