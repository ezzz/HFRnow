// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

/// Where each account stopped reading each topic, on this device (LOT-090).
///
/// Legacy kept the visible message anchor only while the topic screen was open (`MessagesView.swift:796-801`), so a
/// relaunch or another window lost it. HFR's own flags stay the position shared with other clients; this store keeps
/// the finer one (page, message, offset). Positions only move forward through `advance`, `reset` sets one explicitly,
/// and each account keeps at most `limitPerAccount` topics: recording a new one evicts the least recently updated.
///
/// Like `PseudoListStore`, a failed load never turns into an empty store that a save would write over: reads answer
/// nothing and writes throw until `reload()` succeeds or `discardUnreadableData()` is called.
public actor ReadingPositionStore {
    /// The default number of topics kept per account.
    public static let defaultLimitPerAccount = 500
    /// How long a forgotten position is remembered, so a copy another device pushes meanwhile does not bring it back.
    public static let removalLifetime: TimeInterval = 90 * 24 * 3_600

    /// The number of topics kept per account (at least 1).
    public let limitPerAccount: Int
    private var state: SmallStoreState<ReadingPositionDocument>
    private var feed = ChangeFeed()

    /// Creates a store over `persistence`; nothing is read until the first call.
    public init(
        persistence: any SmallStorePersistence<ReadingPositionDocument>,
        limitPerAccount: Int = ReadingPositionStore.defaultLimitPerAccount
    ) {
        state = SmallStoreState(persistence: persistence, afterLoad: Self.keyedByAccount)
        self.limitPerAccount = max(limitPerAccount, 1)
    }

    // MARK: Reading

    /// The account's position in `topic`; nil when none is stored or the stored data is unreadable.
    public func position(of topic: TopicID, account: String) -> ReadingPosition? {
        state.document()?.accounts[AccountKey.make(account)]?.first { $0.topic == topic }?.position
    }

    /// The account's positions, most recently updated first; empty while the stored data is unreadable.
    public func records(for account: String) -> [ReadingPositionRecord] {
        Self.newestFirst(state.document()?.accounts[AccountKey.make(account)] ?? [])
    }

    /// The account keys (`AccountKey`) holding positions; empty while the stored data is unreadable.
    public func accounts() -> [String] {
        (state.document()?.accounts.keys).map { $0.sorted() } ?? []
    }

    /// The reason writes are refused, or nil when the store is usable (loading it if needed).
    public func loadFailure() -> SmallStoreError? {
        state.failure()
    }

    /// A signal after each saved change, for the iCloud copy (LOT-172).
    public func changes() -> AsyncStream<Void> {
        feed.stream()
    }

    // MARK: Writing

    /// Records `position` when it is past the stored one (`ReadingPosition.isAhead(of:)`) or none is stored.
    /// Returns false, and changes nothing, otherwise.
    @discardableResult
    public func advance(_ topic: TopicID, to position: ReadingPosition, account: String) throws(SmallStoreError) -> Bool {
        try write(topic, position, account: account) { stored in stored.map { position.isAhead(of: $0) } ?? true }
    }

    /// Records `position` whatever the stored one, for example when the user goes back to an earlier page on purpose.
    /// Returns false when it equals the stored position.
    @discardableResult
    public func reset(_ topic: TopicID, to position: ReadingPosition, account: String) throws(SmallStoreError) -> Bool {
        try write(topic, position, account: account) { stored in stored != position }
    }

    /// Forgets the account's position in `topic` at `now`, and remembers it for `removalLifetime`: a merge (iCloud, LOT-172)
    /// skips the topic's records recorded before then (#1595), so the cloud copy of this device does not undo the removal.
    /// Returns false when none was stored.
    @discardableResult
    public func remove(_ topic: TopicID, account: String, now: Date = Date()) throws(SmallStoreError) -> Bool {
        let key = AccountKey.make(account)
        let limit = limitPerAccount
        return try saved(state.mutate { document in
            guard var list = document.accounts[key], let index = list.firstIndex(where: { $0.topic == topic }) else {
                return false
            }
            list.remove(at: index)
            document.accounts[key] = list.isEmpty ? nil : list
            var removals = (document.removals[key] ?? []).filter { $0.topic != topic && Self.isRemembered($0, at: now) }
            removals.append(ReadingPositionRemoval(topic: topic, removedAt: now))
            document.removals[key] = Array(removals.sorted { $0.removedAt > $1.removedAt }.prefix(limit))
            return true
        })
    }

    /// Merges `records` (another device's, through iCloud, LOT-172) into the account's positions: per topic the newest
    /// `updatedAt` wins whatever the page (a move back elsewhere is newer), equal dates go to the position ahead, so
    /// every device ends with the same records. Invalid records are skipped; beyond the limit the newest are kept.
    /// Returns false when nothing changed.
    @discardableResult
    public func merge(_ records: [ReadingPositionRecord], account: String) throws(SmallStoreError) -> Bool {
        let key = try AccountKey.forWriting(account)
        let limit = limitPerAccount
        return try saved(state.mutate { document in
            let stored = document.accounts[key] ?? []
            var byTopic = Dictionary(stored.map { ($0.topic, $0.position) }, uniquingKeysWith: { first, _ in first })
            var removals = Dictionary(
                (document.removals[key] ?? []).map { ($0.topic, $0.removedAt) }, uniquingKeysWith: { first, _ in first }
            )
            for record in records where record.topic.topic > 0 && record.position.isValid {
                // Forgotten here after it was recorded: it stays forgotten; recorded after, it is a new reading.
                if let removedAt = removals[record.topic] {
                    guard record.position.updatedAt > removedAt else { continue }
                    removals[record.topic] = nil
                }
                guard let current = byTopic[record.topic] else {
                    byTopic[record.topic] = record.position
                    continue
                }
                if Self.wins(record.position, over: current) { byTopic[record.topic] = record.position }
            }
            let merged = Array(Self.newestFirst(byTopic.map { ReadingPositionRecord(topic: $0.key, position: $0.value) }).prefix(limit))
            let kept = removals.map { ReadingPositionRemoval(topic: $0.key, removedAt: $0.value) }
            let removalsChanged = Set(kept) != Set(document.removals[key] ?? [])
            guard Set(merged) != Set(stored) || removalsChanged else { return false }
            document.accounts[key] = merged.isEmpty ? nil : merged
            document.removals[key] = kept.isEmpty ? nil : kept
            return true
        })
    }

    /// Forgets every position of `account`, for example when the account is removed from the app.
    /// Returns false when it had none.
    @discardableResult
    public func removeAccount(_ account: String) throws(SmallStoreError) -> Bool {
        let key = AccountKey.make(account)
        return try saved(state.mutate { document in
            // The account's own data goes whole: the removals with it.
            document.removals[key] = nil
            return document.accounts.removeValue(forKey: key) != nil
        })
    }

    // MARK: Recovery

    /// Reads the stored data again, for example after the user restored a file. Returns the failure if any.
    @discardableResult
    public func reload() -> SmallStoreError? {
        state.reload()
    }

    /// Sets the unreadable data aside (a `.corrupt` copy for files, never a deletion) and starts empty.
    /// Only call it after the user agreed: this is the single way out of a failed load.
    public func discardUnreadableData() throws(SmallStoreError) {
        if try state.discardUnreadableData() { feed.signal() }
    }

    // MARK: Internals

    private func saved(_ changed: Bool) -> Bool {
        if changed { feed.signal() }
        return changed
    }

    /// Validates, then stores `position` for `topic` when `accepts` says so, evicting beyond the limit.
    private func write(
        _ topic: TopicID, _ position: ReadingPosition, account: String, accepts: (ReadingPosition?) -> Bool
    ) throws(SmallStoreError) -> Bool {
        let key = try AccountKey.forWriting(account)
        guard topic.topic > 0, position.isValid else { throw .invalidValue(reason: "invalid position") }
        let limit = limitPerAccount
        return try saved(state.mutate { document in
            var list = document.accounts[key] ?? []
            let index = list.firstIndex { $0.topic == topic }
            guard accepts(index.map { list[$0].position }) else { return false }
            if let index {
                list[index].position = position
            } else {
                list.append(ReadingPositionRecord(topic: topic, position: position))
            }
            if list.count > limit {
                // The record just written is kept even when its date is older than the others' (a clock change).
                let kept = Self.newestFirst(list.filter { $0.topic != topic }).prefix(limit - 1)
                list = Array(kept) + [ReadingPositionRecord(topic: topic, position: position)]
            }
            document.accounts[key] = list
            // Recorded again here: the earlier removal no longer applies.
            if document.removals[key]?.contains(where: { $0.topic == topic }) == true {
                document.removals[key] = document.removals[key]?.filter { $0.topic != topic }.nilIfEmpty
            }
            return true
        })
    }

    private static func isRemembered(_ removal: ReadingPositionRemoval, at now: Date) -> Bool {
        now.timeIntervalSince(removal.removedAt) < removalLifetime
    }

    /// The document with its accounts under their key (#1184). Files written before stored positions under the spelling the
    /// reader used: the spellings of one key are merged, per topic the position that `wins`, nothing dropped (the limit is
    /// applied by the next `advance`, `reset` or `merge` of that account). A document already keyed is returned as it is.
    static func keyedByAccount(_ document: ReadingPositionDocument) -> ReadingPositionDocument {
        guard document.accounts.keys.contains(where: { AccountKey.make($0) != $0 }) else { return document }
        var keyed = document
        keyed.accounts = [:]
        for name in document.accounts.keys.sorted() {
            let key = AccountKey.make(name)
            var byTopic: [TopicID: ReadingPosition] = [:]
            for record in (keyed.accounts[key] ?? []) + (document.accounts[name] ?? []) {
                if let current = byTopic[record.topic], !Self.wins(record.position, over: current) { continue }
                byTopic[record.topic] = record.position
            }
            keyed.accounts[key] = Self.newestFirst(byTopic.map { ReadingPositionRecord(topic: $0.key, position: $0.value) })
        }
        return keyed
    }

    /// Whether `incoming` replaces `current` for one topic: the newest `updatedAt`, equal dates to the position ahead.
    private static func wins(_ incoming: ReadingPosition, over current: ReadingPosition) -> Bool {
        incoming.updatedAt > current.updatedAt || (incoming.updatedAt == current.updatedAt && incoming.isAhead(of: current))
    }

    /// Most recently updated first; ties broken by topic so the order never depends on storage order.
    private static func newestFirst(_ records: [ReadingPositionRecord]) -> [ReadingPositionRecord] {
        records.sorted { lhs, rhs in
            if lhs.position.updatedAt != rhs.position.updatedAt { return lhs.position.updatedAt > rhs.position.updatedAt }
            if lhs.topic.category.queryValue != rhs.topic.category.queryValue {
                return lhs.topic.category.queryValue < rhs.topic.category.queryValue
            }
            return lhs.topic.topic < rhs.topic.topic
        }
    }
}

private extension Array {
    var nilIfEmpty: [Element]? { isEmpty ? nil : self }
}
