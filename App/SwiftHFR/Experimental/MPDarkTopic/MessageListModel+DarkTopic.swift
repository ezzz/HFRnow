import HFRModels
import HFRStorage
import Observation

// EXPERIMENTAL(mpDarkTopic, #858): the app's own position (MP storage off too) and the unread mark until the last page are
// what the option governs; with it on, the position is the further of the app's and the flag (`MessageListModel+MPFlag.swift`,
// legacy's flag, which moves whenever MP storage is on, #1727).
// Differences from legacy (@ 87fe0d1c): the app keeps its own position (MP storage off too) and a row stays marked unread
// until its last page was reached (#858 items 2 and 3).
extension MessageListModel {
    /// Whether « MP multiples → dark topic » is on for the account (Réglages › Expérimental); off logged out. It governs the app's
    /// own positions and the unread mark, not legacy's flag (#1727).
    var darkTopicIsOn: Bool { MPDarkTopic.isOn(for: mpStorage) }

    /// Whether `thread` was left before its last page (#858 item 3): an app-side unread mark, whatever HFR's icon says. A
    /// new message on a new page brings it back; one on the page reached makes HFR's own state unread.
    func isNotFullyRead(_ thread: PrivateMessageThread) -> Bool {
        // The option's: legacy's flag alone never marks a row unread (#1727).
        guard darkTopicIsOn, let position = position(for: thread) else { return false }
        return position.page < thread.summary.pageCount
    }

    /// Whether the row shows unread: HFR's state as the list knows it (`isUnread`), or left before its last page. Display only:
    /// the badge and the segment counts stay HFR's.
    func showsUnread(_ thread: PrivateMessageThread) -> Bool {
        isUnread(thread) || isNotFullyRead(thread)
    }

    /// The group conversation `topic`'s app position moves forward to `reached`, in the list and in the store (`reached(_:in:)`,
    /// with the option on).
    func keepPosition(_ reached: MPReachedMessage, of topic: TopicID) async {
        let position = ReadingPosition(page: reached.page, messageNumber: reached.lastMessage)
        if darkTopic.positions[topic].map({ position.isAhead(of: $0) }) ?? true {
            darkTopic.positions[topic] = position
        }
        _ = await darkTopic.store?.advance(topic, to: position)
    }

    /// Reads the app's positions again (after a list load: another window or device may have moved them).
    func reloadPositions() async {
        guard darkTopicIsOn, let readingPositions = darkTopic.store else { return }
        let stored = await readingPositions.positions()
        // A position reached while the read ran is ahead of what it read: keep the further one.
        darkTopic.positions = stored.merging(darkTopic.positions) { read, local in local.isAhead(of: read) ? local : read }
    }
}

// EXPERIMENTAL(mpDarkTopic, #858): the list's state for the option, in one place.
/// The app's positions of the group conversations as the list shows them.
@MainActor
@Observable
final class MPDarkTopicPositions {
    /// Where the account's positions are kept; nil logged out.
    let store: MPReadingPositions?
    /// The positions last read from `store`, moved forward by `MessageListModel.keepPosition(_:of:)`.
    var positions: [TopicID: ReadingPosition] = [:]

    /// The state over `store`, empty until the list loads.
    init(store: MPReadingPositions?) {
        self.store = store
    }
}
