import Foundation
import HFRModels
import HFRParsing
import HFRStorage

// Port of HFRswift/Swift/MessagesView.swift (updateMPStorageFlagIfNeeded, :3582-3606) @ 87fe0d1c, where `lastMessageAnchor` is
// the last message of the page shown. Moved out of Experimental/ (#1806): the flag it builds moves whenever MP storage is on.
/// What a group conversation's reader reached (#858): the page shown and its last message, the legacy flag's `page` and
/// `href` (`MessagesView.swift:3586-3606` @ 87fe0d1c, where `lastMessageAnchor` is the page's last message).
struct MPReachedMessage: Equatable, Sendable {
    /// The page shown, from 1.
    var page: Int
    /// `numreponse` of its last message.
    var lastMessage: Int

    /// What `page` shows of the conversation `source` asked for; nil before a load, for a notice or an empty page, for another
    /// conversation, and for the quote view (#1039), whose posts come from anywhere in the conversation under page 1.
    init?(page: ReaderPage?, source: ReaderTarget.Source?, of thread: PrivateMessageThread) {
        guard case .topic(let asked)? = source, let page, let topic = thread.summary.topicID, asked.topic == topic.topic,
              page.topicID.map({ $0.topic == topic.topic }) ?? true,
              let last = page.messages.last(where: { !$0.isContinuation }) else { return nil }
        self.page = max(page.currentPage, 1)
        lastMessage = last.numreponse
    }

    /// What `reader`, a reader of `thread`, shows (`init(page:source:of:)`).
    @MainActor
    init?(reader: TopicReaderModel, of thread: PrivateMessageThread) {
        self.init(page: reader.page, source: reader.shown?.source, of: thread)
    }

    /// Creates a reached message.
    init(page: Int, lastMessage: Int) {
        self.page = page
        self.lastMessage = lastMessage
    }

    /// The legacy flag of conversation `topic` at this message, `p` read from the row's link (`R13a`: `p=1`).
    func flag(topic: Int, rowLink: String?) -> MPStorageMPFlag {
        let pValue = rowLink.flatMap { URLComponents(string: $0)?.queryItems?.first { $0.name == "p" }?.value }
        return MPStorageMPFlag(conversation: topic, page: page, lastMessage: lastMessage, pValue: pValue)
    }
}
