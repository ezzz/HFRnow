// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

/// What one account was last notified of, and when it was last checked (LOT-091, FEAT-005 proposed by Bybifok).
///
/// Legacy kept one global count (`nb_mp`) and notified when a check read a higher one (`MPBackgroundService.swift:93-101`
/// on `origin/master` at `21173e77`, ObjC `HFRplusAppDelegate.m:251-266`), whatever the account. Here each account has
/// its ledger: the unread count (same rule, the count last recorded is the baseline), the unread conversations and the
/// last post of each flagged topic. A part never recorded is a baseline for conversations and flags (the first check
/// notifies nothing), and 0 for the count, as legacy's `integerForKey` default. A pure value: `NotificationLedgerStore`
/// keeps one per account.
public struct NotificationLedger: Sendable, Hashable, Codable {
    /// The number of flagged topics kept; recording more drops the ones whose last post is the oldest.
    public static let topicLimit = 500

    /// The unread count last recorded; nil when none was.
    public private(set) var unreadPrivateMessages: Int?
    /// The unread conversations last recorded, sorted; nil when none were.
    public private(set) var unreadThreads: [Int]?
    /// The reply count and last post of each unread conversation recorded, by topic number; nil when none was recorded
    /// (a ledger written before #571: the first check that carries marks is their baseline, no news).
    public private(set) var unreadThreadMarks: [UnreadThreadMark]?
    /// The latest last post recorded per flagged topic, latest first; nil when no flags list was recorded.
    public private(set) var flaggedTopics: [FlaggedTopicStamp]?
    /// The latest last post among the topics dropped by `topicLimit`: a topic not recorded is news only after it, so a
    /// dropped topic listed again unchanged is not notified again. Nil while none was dropped.
    public private(set) var flagWatermark: Date?
    /// When the account was last checked; nil when it never was.
    public private(set) var lastCheck: Date?

    /// An empty ledger: nothing notified, never checked.
    public init() {}

    /// What `summary` holds that this ledger has not recorded. An invalid summary (see `record`) is no news.
    public func diff(summary: NotificationSummary) -> NotificationNews {
        var news = NotificationNews()
        guard summary.invalidReason == nil else { return news }
        if let count = summary.unreadPrivateMessages {
            news.newPrivateMessages = max(0, count - max(0, unreadPrivateMessages ?? 0))
        }
        if let threads = summary.unreadThreads, let known = unreadThreads {
            var moved = threads.subtracting(known)
            if let marks = summary.unreadThreadMarks, let recorded = unreadThreadMarks {
                // Still unread, and its row moved forward: a reply in an unread conversation (#571). A conversation with no
                // recorded mark has no baseline yet: no news.
                let before = Self.highest(recorded)
                for (topic, mark) in Self.highest(marks) where threads.contains(topic) {
                    if let old = before[topic], mark.movedForward(from: old) { moved.insert(topic) }
                }
            }
            news.newThreads = moved.sorted()
        }
        if let stamps = summary.flaggedTopics, let known = flaggedTopics {
            let notified = Self.latest(known)
            news.topics = Self.latestPerTopic(stamps).filter { stamp in
                if let recorded = notified[stamp.topic] { return stamp.lastPost > recorded }
                return flagWatermark.map { stamp.lastPost > $0 } ?? true
            }
        }
        return news
    }

    /// Records `summary` as notified: its count and conversations replace the stored ones (a count that went down is
    /// the new baseline, as legacy stored every count it read), each flagged topic keeps its latest last post. Parts
    /// the summary leaves nil are kept. Idempotent; returns false when nothing changed. A summary with a negative count
    /// or a topic number not positive is not recorded (`NotificationLedgerStore` throws for it).
    @discardableResult
    public mutating func record(_ summary: NotificationSummary) -> Bool {
        guard summary.invalidReason == nil else { return false }
        let before = self
        if let count = summary.unreadPrivateMessages {
            unreadPrivateMessages = count
        }
        if let listed = summary.unreadThreads {
            let threads = listed.union(stillUnreadOffPage(summary))
            unreadThreads = threads.sorted()
            // Marks follow the unread set: a conversation read here drops its mark; one with no mark in this summary keeps
            // the one it had. The highest count and latest date win, as flags do, so a stale list shown in the app (the
            // background check recorded a newer reply since) cannot lower the baseline and notify the reply twice.
            var kept = Self.highest(unreadThreadMarks ?? [])
            for (topic, mark) in Self.highest(summary.unreadThreadMarks ?? []) where threads.contains(topic) {
                kept[topic] = kept[topic].map { $0.merged(with: mark) } ?? mark
            }
            let marks = kept.values.filter { threads.contains($0.topic) }.sorted { $0.topic < $1.topic }
            unreadThreadMarks = marks.isEmpty && summary.unreadThreadMarks == nil && unreadThreadMarks == nil ? nil : marks
        }
        if let stamps = summary.flaggedTopics {
            var latest = Self.latest(flaggedTopics ?? [])
            for stamp in stamps {
                latest[stamp.topic] = max(latest[stamp.topic] ?? stamp.lastPost, stamp.lastPost)
            }
            let ordered = latest.map { FlaggedTopicStamp(topic: $0.key, lastPost: $0.value) }.sorted(by: Self.latestFirst)
            flaggedTopics = Array(ordered.prefix(Self.topicLimit))
            if let dropped = ordered.dropFirst(Self.topicLimit).first?.lastPost {
                flagWatermark = max(flagWatermark ?? dropped, dropped)
            }
        }
        return self != before
    }

    /// One conversation read here (`mark` nil) or marked unread here (`mark` given), applied to the recorded set alone (#1006):
    /// the rest of the set is kept, so a list shown from before a background check cannot take that check's conversations
    /// out of the ledger (they would be notified twice). A read drops the conversation and its mark, so its next reply is
    /// news again, whether or not the list that showed it called it unread; a mark unread adds it with the highest mark, the
    /// member's own action being no news. Nothing changes while no set was recorded (the first check is the baseline), nor for
    /// a topic number not positive. Returns false when nothing changed.
    @discardableResult
    public mutating func setThread(_ topic: Int, unread mark: UnreadThreadMark?) -> Bool {
        guard topic > 0, var threads = unreadThreads, mark.map({ $0.topic == topic && $0.repliesCount >= 0 }) ?? true else {
            return false
        }
        let before = self
        var marks = Self.highest(unreadThreadMarks ?? [])
        if let mark {
            threads.append(topic)
            marks[topic] = marks[topic].map { $0.merged(with: mark) } ?? mark
        } else {
            threads.removeAll { $0 == topic }
            marks[topic] = nil
        }
        unreadThreads = Array(Set(threads)).sorted()
        if unreadThreadMarks != nil || mark != nil {
            unreadThreadMarks = marks.values.sorted { $0.topic < $1.topic }
        }
        return self != before
    }

    /// Forgets the unread conversations, not the count: the next set recorded is a baseline, no news. For an MP announced from the
    /// count alone, whose conversation is unknown (#2054). Returns false when none was recorded.
    @discardableResult
    public mutating func forgetThreads() -> Bool {
        guard unreadThreads != nil || unreadThreadMarks != nil else { return false }
        unreadThreads = nil
        unreadThreadMarks = nil
        return true
    }

    /// Records a check at `date`, whatever it found. Returns false
    /// when that date is already the last check.
    @discardableResult
    public mutating func markChecked(at date: Date) -> Bool {
        guard lastCheck != date else { return false }
        lastCheck = date
        return true
    }

    // MARK: Internals

    /// The recorded unread conversations a list read does not hold: pushed off page 1, still unread as far as anyone knows (#2054). None
    /// when the summary does not say what the list holds, or when its count leaves no unread conversation outside the list.
    private func stillUnreadOffPage(_ summary: NotificationSummary) -> Set<Int> {
        guard let known = unreadThreads, let listed = summary.listedThreads, let unread = summary.unreadThreads else { return [] }
        if let count = summary.unreadPrivateMessages, count <= unread.count { return [] }
        return Set(known).subtracting(listed)
    }

    /// One mark per topic: the highest reply count and the latest date among the marks given for it.
    private static func highest(_ marks: [UnreadThreadMark]) -> [Int: UnreadThreadMark] {
        marks.reduce(into: [:]) { result, mark in
            result[mark.topic] = result[mark.topic].map { $0.merged(with: mark) } ?? mark
        }
    }

    private static func latest(_ stamps: [FlaggedTopicStamp]) -> [TopicID: Date] {
        stamps.reduce(into: [:]) { latest, stamp in
            latest[stamp.topic] = max(latest[stamp.topic] ?? stamp.lastPost, stamp.lastPost)
        }
    }

    /// One stamp per topic, the latest, where the topic first appears.
    private static func latestPerTopic(_ stamps: [FlaggedTopicStamp]) -> [FlaggedTopicStamp] {
        let latest = latest(stamps)
        var seen = Set<TopicID>()
        return stamps.compactMap { stamp in
            guard seen.insert(stamp.topic).inserted, let date = latest[stamp.topic] else { return nil }
            return FlaggedTopicStamp(topic: stamp.topic, lastPost: date)
        }
    }

    /// Latest last post first, ties in the small stores' topic order so the saved order is stable.
    private static func latestFirst(_ lhs: FlaggedTopicStamp, _ rhs: FlaggedTopicStamp) -> Bool {
        lhs.lastPost == rhs.lastPost ? TopicOrder.precedes(lhs.topic, rhs.topic) : lhs.lastPost > rhs.lastPost
    }
}
