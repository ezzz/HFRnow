// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

/// Everything the reading-position store persists, in one file so a save is atomic across accounts.
public struct ReadingPositionDocument: SmallStoreDocument {
    /// Format version written by this code. A larger version on disk is never overwritten (see `ReadingPositionStore`).
    public static let currentVersion = 1

    /// A document without any position.
    public static var empty: Self { Self() }
    /// Dates as seconds since 1970, a plain JSON number: the same on Darwin and Linux; keys sorted.
    public static var fileFormat: SmallStoreFileFormat {
        SmallStoreFileFormat(
            encoder: {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                encoder.dateEncodingStrategy = .secondsSince1970
                return encoder
            },
            decoder: {
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .secondsSince1970
                return decoder
            }
        )
    }

    /// Format version.
    public var version: Int
    /// Records keyed by the account key (`AccountKey`), one per topic, in no particular order. Files written before #1184
    /// may hold other spellings of a key: the store merges them on read.
    public var accounts: [String: [ReadingPositionRecord]]
    /// Positions forgotten on this device (#1595), by account key: a merge never brings back a position recorded before it.
    /// Absent in files written before; omitted from the file while empty.
    public var removals: [String: [ReadingPositionRemoval]]

    /// Creates a document.
    public init(
        version: Int = ReadingPositionDocument.currentVersion, accounts: [String: [ReadingPositionRecord]] = [:],
        removals: [String: [ReadingPositionRemoval]] = [:]
    ) {
        self.version = version
        self.accounts = accounts
        self.removals = removals
    }

    private enum CodingKeys: String, CodingKey {
        case version, accounts, removals
    }

    /// Decodes a document; files written before `removals` read it as empty.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        accounts = try container.decode([String: [ReadingPositionRecord]].self, forKey: .accounts)
        removals = try container.decodeIfPresent([String: [ReadingPositionRemoval]].self, forKey: .removals) ?? [:]
    }

    /// Encodes a document; `removals` only when there are some, so a file stays what older versions wrote.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(version, forKey: .version)
        try container.encode(accounts, forKey: .accounts)
        if !removals.isEmpty { try container.encode(removals, forKey: .removals) }
    }
}

/// A position forgotten on this device: the topic and when, so a merge keeps only what was recorded after (#1595).
public struct ReadingPositionRemoval: Sendable, Hashable, Codable {
    /// The topic.
    public var topic: TopicID
    /// When the position was forgotten.
    public var removedAt: Date

    /// Creates a removal.
    public init(topic: TopicID, removedAt: Date) {
        self.topic = topic
        self.removedAt = removedAt
    }
}
