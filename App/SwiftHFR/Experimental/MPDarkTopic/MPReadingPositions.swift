import Foundation
import HFRModels
import HFRStorage

// EXPERIMENTAL(mpDarkTopic, #858): adds the app's own position of a group conversation to the MPStorage flags it read only.
// Port of HFRswift/Swift/MessagesView.swift (updateMPStorageFlagIfNeeded, :3582-3606) and HFRswift/Swift/MPListView.swift
// (topicsDecoratedWithMPStorageFlags, :354-373) @ 87fe0d1c. Differences: the position is also kept in the app (LOT-090's store),
// so the option works with MP storage off; the row keeps an unread mark until the last page was reached (#858 item 3).
/// Where the account stopped in each group conversation, in the app (#858 item 2): LOT-090's reading-position store, which
/// the reader already feeds with the topmost message it shows; here a page load moves it to that page's last message, as
/// legacy moves its MPStorage flag.
struct MPReadingPositions: Sendable {
    /// The account's key (`md_user` value).
    let account: String
    /// The store read and written; the process-wide one unless a test gives its own.
    var store = LiveReaderPositionRecorder.store

    /// The account's positions in private conversations; empty while the store cannot be read.
    func positions() async -> [TopicID: ReadingPosition] {
        let records = await store.records(for: account).filter { $0.topic.category == .privateMessages }
        // Newest first: a duplicate (none is expected) keeps the newest.
        return Dictionary(records.map { ($0.topic, $0.position) }, uniquingKeysWith: { newest, _ in newest })
    }

    /// Moves the position in `topic` forward to `position`; false when it is not ahead or the store refused it (a full disk loses a
    /// position, never the reading).
    func advance(_ topic: TopicID, to position: ReadingPosition) async -> Bool {
        (try? await store.advance(topic, to: position, account: account)) ?? false
    }
}
