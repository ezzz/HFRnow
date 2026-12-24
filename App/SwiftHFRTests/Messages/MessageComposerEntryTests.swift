import Foundation
import HFRClient
import HFRModels
import HFRParsing
@testable import SwiftHFR
import Testing

/// Answering in a conversation (LOT-128). A new MP starts from a message or a profile only (`AuthorProfileFlowTests`,
/// `AuthorActionHandlerTests`): the list has no button for it, as legacy (#2034).
@MainActor
struct MessageComposerEntryTests {
    /// Legacy's toolbar holds « Actualiser » alone beside the account menu (`MPListView.swift:668-700` @ 87fe0d1c).
    @Test func theMessagesListOffersNoNewMessage() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Messages/MessageListView.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        #expect(!source.contains("ReplyComposer"))
        #expect(!source.contains("square.and.pencil"))
        #expect(source.components(separatedBy: "ToolbarItem(").count == 2)
    }

    // MARK: Reply in a conversation

    /// `RA1` (the owner's thread) carries the answer link of `R47b`, the MP reply composer: the reader offers "Répondre".
    @Test func aCapturedConversationOffersTheReply() throws {
        let html = try #require(String(data: try LiveTopicPageSourceTests.capture("RA1-mp-thread-after-create.html"), encoding: .utf8))
        let pageURL = url("https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=prive&post=3207033&page=1")
        let page = try LiveTopicPageSource.parse(html, pageURL: pageURL, normalizer: LiveTopicPageSourceTests.MarkingNormalizer())
        let topic = TopicID(category: .privateMessages, topic: 3207033)
        #expect(page.topicID == topic)
        #expect(page.answerURL?.absoluteString == "https://forum.hardware.fr/message.php?config=hfr.inc&cat=prive&post=3207033"
            + "&page=1&p=1&subcat=0&sondage=0&owntopic=0&new=0")
        #expect(page.answerURL.flatMap { HFRURL.topicID(in: $0.absoluteString) } == topic)
    }
}
