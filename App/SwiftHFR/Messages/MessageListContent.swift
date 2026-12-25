import HFRModels
import HFRParsing

/// The private message list ready to display: page 1, the only one, as legacy (#2054).
struct MessageListContent: Sendable, Equatable {
    /// Conversations in page order, each with its own unread state and group flag.
    var threads: [PrivateMessageThread]
    /// Why there is no row, when there is none.
    var emptyReason: EmptyReason?

    /// Conversations of this page the member has not read; the mailbox total is the badge's (home page), not this.
    var unreadCount: Int { threads.filter(\.isUnread).count }

    init(threads: [PrivateMessageThread], emptyReason: EmptyReason?) {
        self.threads = threads
        self.emptyReason = emptyReason
    }

    init(page list: PrivateMessageListPage) {
        threads = list.threads
        emptyReason = list.threads.isEmpty ? .nothing : nil
    }

    /// What a logged-out visitor sees: no request is made, the list asks for a login.
    static let signedOut = MessageListContent(threads: [], emptyReason: .signInRequired(nil))
}
