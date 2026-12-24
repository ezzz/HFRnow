import HFRModels

// Port of HFRswift/Swift/MPListView.swift (markTopicAsUnread, requestDeleteTopic, deleteTopic, :527-575) @ 87fe0d1c. Differences:
// GAP-116, GAP-117; a delete HFR did not confirm reloads the list; a load that left before the action does not undo it.
/// The two actions of a row's menu that write to HFR (#676). Each is sent once, on the member's action only.
extension MessageListModel {
    /// "Marquer non lu" is offered: an account is current and the row shows read (legacy `isViewed`, `:802`).
    func offersMarkUnread(_ thread: PrivateMessageThread) -> Bool {
        offersDelete(thread) && !isUnread(thread)
    }

    /// "Supprimer" is offered: an account is current and the row names its conversation.
    func offersDelete(_ thread: PrivateMessageThread) -> Bool {
        threadActions != nil && thread.summary.topicID != nil
    }

    /// A write of this row is in flight: both entries are disabled (legacy `isProcessing`).
    func isProcessing(_ thread: PrivateMessageThread) -> Bool { processingThreads.contains(thread.id) }

    /// "Marquer non lu": on HFR's confirmation the row shows unread and the badge gains one; otherwise the row stays and
    /// `rowActionFailure` says why.
    func markUnread(_ thread: PrivateMessageThread) async {
        guard let threadActions, offersMarkUnread(thread), processingThreads.insert(thread.id).inserted else { return }
        defer { processingThreads.remove(thread.id) }
        switch await threadActions.markUnread(thread) {
        case .done:
            if !isUnread(listed(thread)) { privateMessageCount?.adjust(by: 1) }
            markedUnread[thread.id] = loadCount
            await recordUnread(listed(thread))
        case .failed(let reason), .retryable(let reason):
            rowActionFailure = reason
        }
    }

    /// "Supprimer" was picked: the list asks first, nothing is sent (`:548-550`).
    func askToDelete(_ thread: PrivateMessageThread) {
        guard offersDelete(thread) else { return }
        pendingDeletion = thread
    }

    /// The member confirmed the delete of `thread`. On HFR's confirmation the row goes, its open reader closes and the badge loses
    /// one if it was unread; otherwise the row stays and `rowActionFailure` says why.
    func delete(_ thread: PrivateMessageThread) async {
        guard let threadActions, offersDelete(thread), processingThreads.insert(thread.id).inserted else { return }
        defer { processingThreads.remove(thread.id) }
        switch await threadActions.delete(thread) {
        case .deleted:
            if isUnread(listed(thread)) { privateMessageCount?.adjust(by: -1) }
            deletedThreads[thread.id] = loadCount
            if selected?.id == thread.id { selected = nil }
        case .failed(let reason):
            rowActionFailure = reason
        case .unconfirmed(let reason):
            rowActionFailure = reason
            await refresh()
        }
    }
}
