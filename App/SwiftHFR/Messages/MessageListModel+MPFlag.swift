import HFRModels
import HFRStorage

// The group rows' MPStorage flag (`flagLabel`, the opening at it, the flag moved by the reader) shows and moves whenever MP
// storage is on, as legacy (#1727); out of Experimental/ since #1806. The option « MP multiples → dark topic » only adds its own
// position and the unread mark (`MessageListModel+DarkTopic.swift`).
// Port of HFRswift/Swift/MPListView.swift (topicsDecoratedWithMPStorageFlags, :354-373; interlocutorLabel, :775-786),
// HFRswift/Swift/Common.swift (TopicOpenPolicy `.privateMessages`, :2738-2742) and HFRswift/Swift/MessagesView.swift
// (updateMPStorageFlagIfNeeded, :3582-3606) @ 87fe0d1c. Difference: the flag is sent once per visit, not at every page load.
extension MessageListModel {
    /// Where the member stopped in `thread`: the MPStorage flag (MP storage on, as legacy), or the further of it and the app's
    /// own position when the option is on; nil for a one-to-one conversation or when neither is known.
    func position(for thread: PrivateMessageThread) -> MPConversationPosition? {
        guard thread.isGroup, let topic = thread.summary.topicID else { return nil }
        // EXPERIMENTAL(mpDarkTopic, #858): the app's own position, with the option on.
        let local = darkTopicIsOn ? darkTopic.positions[topic] : nil
        return MPConversationPosition.furthest(local: local, flag: mpStorage?.flag(for: thread))
    }

    /// The group row's position as legacy wrote its flag, `⚑ <page> / <max>` (`MPListView.swift:775-786` @ 87fe0d1c), max being
    /// at least the position's page (`:368`); nil without one (one-to-one rows, nothing read or flagged yet).
    func flagLabel(for thread: PrivateMessageThread) -> String? {
        guard let page = position(for: thread)?.page else { return nil }
        let current = max(page, 1)
        return "⚑ \(current) / \(max(thread.summary.pageCount, current))"
    }

    /// The reader of `thread` shows `reached` (a page load): the MPStorage flag moves forward to that page's last message in the
    /// device copy (sent when the conversation is left), whenever MP storage is on, as legacy (#1727). Nothing for a one-to-one
    /// conversation.
    func reached(_ reached: MPReachedMessage, in thread: PrivateMessageThread) async {
        guard thread.isGroup, let topic = thread.summary.topicID else { return }
        // EXPERIMENTAL(mpDarkTopic, #858): the app's own position, with the option on, before the flag.
        if darkTopicIsOn { await keepPosition(reached, of: topic) }
        await mpStorage?.moveFlag(of: thread, to: reached)
    }

    /// Records `reached` once the ones before it are recorded (the reader's page loads, in order), so a send on leaving waits
    /// for every page shown (#858, Fable round 1).
    func noteReached(_ reached: MPReachedMessage, in thread: PrivateMessageThread) {
        let previous = self.reaching
        self.reaching = Task {
            await previous?.value
            await self.reached(reached, in: thread)
        }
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
        let pending = reaching
        flagSend = Task {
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
