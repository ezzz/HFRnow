import HFRModels
import HFRStorage

// LOT-140: what the MP notifications need from the list, apart from the model's main file.
extension MessageListModel {
    /// `thread`, marked unread here, to the ledger alone (#1006), with the reply count and last post its row shows: the member's
    /// own mark unread is not news. Nothing without a thread number.
    func recordUnread(_ thread: PrivateMessageThread) async {
        guard let ledgerThread, let content = loader.value, content != .signedOut,
              let topic = thread.summary.topicID?.topic else { return }
        let summary = thread.summary
        await ledgerThread(topic, UnreadThreadMark(topic: topic, repliesCount: summary.repliesCount, lastPost: summary.lastPost?.date))
    }

    /// The list's unread conversations as shown now (HFR's state, less what was read here, plus what was marked unread here),
    /// to the ledger (LOT-140). Called after the newest load applied only: a read or a mark unread here reaches the ledger
    /// through `ledgerThread`, one conversation at a time (#1006). No count: the list
    /// carries none, and the badge's may be stale (review r3). Nothing for the signed-out content.
    func recordReadState() async {
        guard let ledgerSeen, let content = loader.value, content != .signedOut else { return }
        await ledgerSeen(MPNotificationLedger.seenSummary(of: content.threads.filter(isUnread), in: content.threads))
    }

    /// The row the list holds now for `thread`'s conversation, else `thread`: the reader keeps the value of the tap, which a
    /// later load may have made stale (a row since read must not take a second one off the badge, #762). Off the page, the
    /// thread's "opened here" mark is kept by `load`, so the fallback still reads as read.
    func listed(_ thread: PrivateMessageThread) -> PrivateMessageThread {
        loader.value?.threads.first { $0.id == thread.id } ?? thread
    }
}
