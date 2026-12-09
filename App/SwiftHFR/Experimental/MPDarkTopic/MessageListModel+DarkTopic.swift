import HFRModels
import HFRStorage
import Observation

// The group rows' MPStorage flag (`flagLabel`, the opening at it) shows and moves whenever MP storage is on, as legacy (#1727).
// EXPERIMENTAL(mpDarkTopic, #858): the app's own position (MP storage off too) and the unread mark until the last page are
// what the option governs; with it on, the position is the further of the app's and the flag.
// Port of HFRswift/Swift/MPListView.swift (topicsDecoratedWithMPStorageFlags, :354-373; interlocutorLabel, :775-786),
// HFRswift/Swift/Common.swift (TopicOpenPolicy `.privateMessages`, :2738-2742) and HFRswift/Swift/MessagesView.swift
// (updateMPStorageFlagIfNeeded, :3582-3606) @ 87fe0d1c. Differences: the app keeps its own position (MP storage off too) and
// a row stays marked unread until its last page was reached (#858 items 2 and 3); the flag is sent once per visit.
extension MessageListModel {
    /// Whether « MP multiples → dark topic » is on for the account (Réglages › Expérimental); off logged out. It governs the app's
    /// own positions and the unread mark, not legacy's flag (#1727).
    var darkTopicIsOn: Bool { MPDarkTopic.isOn(for: mpStorage) }

    /// Where the member stopped in `thread`: the furthest of the app's position (option on only) and the MPStorage flag (MP
    /// storage on, as legacy); nil for a one-to-one conversation or when neither is known.
    func position(for thread: PrivateMessageThread) -> MPConversationPosition? {
        guard thread.isGroup, let topic = thread.summary.topicID else { return nil }
        return MPConversationPosition.furthest(
            local: darkTopicIsOn ? darkTopic.positions[topic] : nil, flag: mpStorage?.flag(for: thread)
        )
    }

    /// The group row's position as legacy wrote its flag, `⚑ <page> / <max>` (`MPListView.swift:775-786` @ 87fe0d1c), max being
    /// at least the position's page (`:368`); nil without one (one-to-one rows, nothing read or flagged yet).
    func flagLabel(for thread: PrivateMessageThread) -> String? {
        guard let page = position(for: thread)?.page else { return nil }
        let current = max(page, 1)
        return "⚑ \(current) / \(max(thread.summary.pageCount, current))"
    }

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

    /// The reader of `thread` shows `reached` (a page load): the app's position moves forward to that page's last message, and
    /// the MPStorage flag with it in the device copy (sent when the conversation is left). The app's own position needs the
    /// option; the flag moves whenever MP storage is on, as legacy (#1727). Nothing for a one-to-one conversation.
    func reached(_ reached: MPReachedMessage, in thread: PrivateMessageThread) async {
        guard thread.isGroup, let topic = thread.summary.topicID else { return }
        if darkTopicIsOn {
            let position = ReadingPosition(page: reached.page, messageNumber: reached.lastMessage)
            if darkTopic.positions[topic].map({ position.isAhead(of: $0) }) ?? true {
                darkTopic.positions[topic] = position
            }
            _ = await darkTopic.store?.advance(topic, to: position)
        }
        await mpStorage?.moveFlag(of: thread, to: reached)
    }

    /// Records `reached` once the ones before it are recorded (the reader's page loads, in order), so a send on leaving waits
    /// for every page shown (#858, Fable round 1).
    func noteReached(_ reached: MPReachedMessage, in thread: PrivateMessageThread) {
        let previous = darkTopic.reaching
        darkTopic.reaching = Task {
            await previous?.value
            await self.reached(reached, in: thread)
        }
    }

    /// Reads the app's positions again (after a list load: another window or device may have moved them).
    func reloadPositions() async {
        guard darkTopicIsOn, let readingPositions = darkTopic.store else { return }
        let stored = await readingPositions.positions()
        // A position reached while the read ran is ahead of what it read: keep the further one.
        darkTopic.positions = stored.merging(darkTopic.positions) { read, local in local.isAhead(of: read) ? local : read }
    }

    /// The conversation `previous` was left for `current`: the flags moved while reading it are sent, in one write.
    func conversationChanged(from previous: PrivateMessageThread?, to current: PrivateMessageThread?) {
        guard let previous, previous.id != current?.id else { return }
        flushMovedFlags()
    }

    /// Sends the flags moved so far, once the pages already shown are recorded: on leaving a conversation, and when its reader
    /// goes off screen or the app leaves the foreground while the row stays selected (iPad).
    func flushMovedFlags() {
        guard let mpStorage else { return }
        let pending = darkTopic.reaching
        darkTopic.flagSend = Task {
            await pending?.value
            await mpStorage.sendMovedFlags()
        }
    }

    /// The opening of a row that has a position: its page, at its message (legacy opens at the flag's link whenever there is one).
    func positionOpening(of thread: PrivateMessageThread) -> (target: ReaderTarget, fromLatestMessage: Bool)? {
        guard let position = position(for: thread), let topic = thread.summary.topicID else { return nil }
        return (ReaderTarget(source: .topic(topic), page: position.page, anchor: position.message), false)
    }
}

// EXPERIMENTAL(mpDarkTopic, #858): the list's state for the option, in one place.
/// The app's positions of the group conversations as the list shows them, and the send of the flags moved in the conversation
/// just left.
@MainActor
@Observable
final class MPDarkTopicPositions {
    /// Where the account's positions are kept; nil logged out.
    let store: MPReadingPositions?
    /// The positions last read from `store`, moved forward by `MessageListModel.reached(_:in:)`.
    var positions: [TopicID: ReadingPosition] = [:]
    /// The send of the flags moved in the conversation just left (tests await it).
    @ObservationIgnored var flagSend: Task<Void, Never>?
    /// The last page shown being recorded (`noteReached(_:in:)`); the next one and the send wait for it.
    @ObservationIgnored var reaching: Task<Void, Never>?

    /// The state over `store`, empty until the list loads.
    init(store: MPReadingPositions?) {
        self.store = store
    }
}
