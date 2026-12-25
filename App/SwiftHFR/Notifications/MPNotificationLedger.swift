import Foundation
import HFRModels
import HFRStorage

/// The device's notification ledger (LOT-091), one instance for the app: the background check (LOT-140), the screens that
/// record what they showed, and later the App Intent (LOT-141) share its actor, so their steps never interleave.
enum MPNotificationLedger {
    static let live = NotificationLedgerStore(
        persistence: FileSmallStorePersistence(
            fileURL: URL.applicationSupportDirectory.appending(path: "Notifications/ledger.json")
        )
    )

    /// Records what the app showed for `account` (LOT-091, legacy `HFRplusAppDelegate.m:706`): the next background check
    /// does not notify it. A failed write is not shown: the cost is one notification the member may already have seen.
    static func recordSeen(_ summary: NotificationSummary, account: String, store: NotificationLedgerStore = live) async {
        _ = try? await store.record(summary, account: account)
    }

    /// Records one conversation read in the app (`mark` nil) or marked unread there for `account`, that conversation alone (#1006):
    /// what a background check recorded since the list was loaded stays. A failed write is not shown, as `recordSeen`.
    static func recordThread(
        _ topic: Int, unread mark: UnreadThreadMark?, account: String, store: NotificationLedgerStore = live
    ) async {
        _ = try? await store.setThread(topic, unread: mark, account: account)
    }

    /// The unread conversations of page 1 of the MP list, as HFR gives them.
    static func seenSummary(of page: PrivateMessageListPage) -> NotificationSummary {
        seenSummary(of: page.threads.filter(\.isUnread), in: page.threads)
    }

    /// The conversations in `unread` with their reply count and last post (#571): a reply in a conversation that was
    /// already unread moves only those (HFR-PROTOCOL §6c LOT-140), so the ledger keeps them and the background check
    /// notifies it; a reply the member saw in the list is recorded here and not notified.
    /// `list` is the whole page: an unread conversation it no longer holds stays in the ledger (#2054).
    static func seenSummary(of unread: [PrivateMessageThread], in list: [PrivateMessageThread]) -> NotificationSummary {
        let rows = unread.compactMap { thread in thread.summary.topicID.map { ($0.topic, thread.summary) } }
        return NotificationSummary(
            unreadThreads: Set(rows.map(\.0)), listedThreads: Set(list.compactMap { $0.summary.topicID?.topic }),
            unreadThreadMarks: rows.map { UnreadThreadMark(topic: $0.0, repliesCount: $0.1.repliesCount, lastPost: $0.1.lastPost?.date) }
        )
    }
}
