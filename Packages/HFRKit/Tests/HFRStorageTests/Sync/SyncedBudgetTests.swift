// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRStorage

/// The worst case of ADR 0013's budget, measured as the stores encode it (LOT-172, ADR 0013 Amendment 2): five
/// accounts, 100 allowlist entries, per account 200 super-favourites, 100 smiley favourites and 200 positions, the
/// synced settings, the schema version and one MPStorage sync-state key per account; and the rehost upload history
/// (#966, Amendment 4): 100 uploads with their three renditions and 100 removals.
@Suite struct SyncedBudgetTests {
    static let accounts = (1...5).map { "pseudo-numero-\($0)" }
    /// Fractional seconds, as `Date()` gives: the longest date encoding.
    static func date(_ index: Int) -> Date {
        Date(timeIntervalSince1970: 1_793_000_000.123_456 + Double(index) * 37.000_123)
    }

    static func size(_ value: SyncedValue) -> Int {
        switch value {
        case .data(let data): data.count
        case .string(let text): text.utf8.count
        case .bool, .int, .double: 8
        }
    }

    @Test func theWorstCaseStaysUnderTheMeasuredBound() throws {
        var values: [String: Int] = [:]
        // Scalar settings: ADR 0013 allows each up to 100 bytes.
        for key in SettingKey.syncedKeys { values[key] = 100 }
        values[SyncedSettingsStore.schemaVersionKey] = 8
        for account in Self.accounts { values["mpstorage.\(account)"] = 64 }

        let allowlist = (1...100).map { PseudoListEntry(pseudo: "Membre-ami-\($0)-xx") }
        values[SyncedListsStore.allowlistKey] = Self.size(SyncedListEnvelope(items: allowlist).value)
        for account in Self.accounts {
            let superFavorites = (1...200).map {
                SuperFavorite(topic: TopicID(category: .forum(13), topic: 1_000_000 + $0), addedAt: Self.date($0))
            }
            let url = try #require(URL(string: "https://forum-images.hardware.fr/images/perso/3/smiley-avec-un-nom-long.gif"))
            let smileys = (1...100).map { AppSmileyFavorite(code: "[:smiley-avec-un-nom-long-\($0):3]", url: url, addedAt: Self.date($0)) }
            let positions = (1...200).map {
                ReadingPositionRecord(
                    topic: TopicID(category: .forum(13), topic: 1_000_000 + $0),
                    position: ReadingPosition(page: 900 + $0, messageNumber: 123_456_789, offset: 4_096, updatedAt: Self.date($0))
                )
            }
            values["superfavorites.\(account)"] = Self.size(SyncedListEnvelope(items: superFavorites).value)
            values["smileyfavorites.\(account)"] = Self.size(SyncedListEnvelope(items: smileys).value)
            values["positions.\(account)"] = Self.size(SyncedListEnvelope(items: positions).value)
        }

        // Chevereto's file names (LOT-056), the longest dates and sizes.
        let uploads = (1...SyncedListsStore.rehostHistoryLimit).map { index in
            let base = "https://img3.super-h.fr/images/2026/11/16/0123456789abcdef0123456789abc\(index)"
            return RehostedImage(
                fullURL: URL(string: "\(base).jpg") ?? URL(filePath: "/"),
                mediumURL: URL(string: "\(base).md.jpg"),
                miniURL: URL(string: "\(base).th.jpg"),
                width: 4_032,
                height: 3_024,
                uploadedAt: Self.date(index),
                // #1754 (ADR 0013 Amendment 8): every upload with a limit, the longest code.
                expiresAt: Self.date(index).addingTimeInterval(1_234_567.891),
                expiration: "PT15M"
            )
        }
        let removals = uploads.map { RehostUploadRemoval(id: $0.id, removedAt: $0.uploadedAt.addingTimeInterval(0.5)) }
        let history = RehostHistoryEnvelope(RehostUploadHistoryDocument(images: uploads, removals: removals), limit: 100)
        values[SyncedListsStore.rehostHistoryKey] = Self.size(history.value)

        let total = values.reduce(0) { $0 + $1.key.utf8.count + $1.value }
        #expect(values.count <= 60, "\(values.count) keys")
        #expect(total < 360 * 1024, "\(total) bytes")
        // Apple's limits, for the record: 1024 keys, 1 MB in all.
        #expect(total < 1024 * 1024)
    }
}
