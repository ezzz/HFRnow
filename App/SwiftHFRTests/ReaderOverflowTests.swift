import HFRClient
import HFRModels
import HFRNetwork
import Testing
@testable import SwiftHFR

/// #645: the reader's "…" overflow reads like legacy's (`MessagesView.swift:5589-5604` @ 87fe0d1c): Rechercher, then
/// Répondre, and the page items last; no post filter (#1940), no offline save (#1948).
struct ReaderOverflowTests {
    @Test func theFullMenuEndsWithThePageItems() {
        #expect(ReaderOverflow.entries(search: true, pages: true) == [.search, .pages])
    }

    @Test func absentEntriesLeaveTheOthersInOrder() {
        #expect(ReaderOverflow.entries(search: false, pages: true) == [.pages])
        #expect(ReaderOverflow.entries(search: false, pages: false).isEmpty)
    }

    /// #1452: legacy's order, Rechercher then Répondre (`MessagesView.swift:5575-5600` @ 87fe0d1c).
    @Test func replyComesRightAfterSearch() {
        #expect(ReaderOverflow.entries(search: true, reply: true, pages: true) == [.search, .reply, .pages])
        #expect(ReaderOverflow.entries(search: false, reply: true, pages: true) == [.reply, .pages])
    }

    /// #2029: legacy's menu has it whenever the page has an answer form (`MessagesView.swift:5587-5600` @ 87fe0d1c), whatever
    /// « Bouton + » says.
    @Test func replyIsInTheOverflowWheneverThePageHasAnAnswerForm() {
        #expect(ReaderOverflow.offersReply(hasComposer: true, hasReplyTarget: true, suspended: false))
        #expect(!ReaderOverflow.offersReply(hasComposer: false, hasReplyTarget: true, suspended: false))
        #expect(!ReaderOverflow.offersReply(hasComposer: true, hasReplyTarget: false, suspended: false))
        #expect(!ReaderOverflow.offersReply(hasComposer: true, hasReplyTarget: true, suspended: true))
    }
}

/// #821: logged out, the reader's menu keeps « Rechercher » and a tap asks to sign in instead of searching.
@MainActor
struct ReaderSearchLoggedOutTests {
    private struct NeverSearch: TopicSearching {
        func search(_ query: TopicSearchQuery) async throws(TopicSearchError) -> TopicSearchResult {
            Issue.record("a search request was sent")
            return .noMatch
        }
    }

    private func offered(topic: Bool = true, suspended: Bool = false) -> Bool {
        ReaderSearchFlow.isOffered(hasTopic: topic, suspended: suspended)
    }

    @Test func theEntryIsInTheMenuWithoutAnAccount() {
        #expect(offered())
        #expect(ReaderOverflow.entries(search: offered(), pages: true) == [.search, .pages])
    }

    /// #2052: a private conversation has it too, as legacy (`MessagesView.swift:5576-5585` @ 87fe0d1c).
    @Test func aPrivateConversationHasTheEntry() async {
        let topic = TopicID(category: .privateMessages, topic: 77)
        let pages = FakeTopicPages { _ in ReaderPage(topicID: topic, title: "MP", currentPage: 1, maxPage: 1, messages: []) }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(topic)), source: pages)
        await reader.onAppear()
        #expect(ReaderSearchFlow.isOffered(model: reader))
    }

    @Test func theEntryStaysOutUnderAnOpenComposer() {
        #expect(!offered(suspended: true))
        #expect(!offered(topic: false))
    }

    @Test func aTapLoggedOutAsksToSignInAndSendsNoSearch() {
        guard case .signIn = ReaderSearchFlow.tap(topic: readerTopic, searcher: nil) else {
            Issue.record("expected the sign-in prompt")
            return
        }
    }

    @Test func aTapLoggedInOpensTheSearch() {
        guard case .search(let topic, _) = ReaderSearchFlow.tap(topic: readerTopic, searcher: NeverSearch()) else {
            Issue.record("expected the search")
            return
        }
        #expect(topic == readerTopic)
    }

    @Test func aPageWithoutTopicDoesNothing() {
        #expect(ReaderSearchFlow.tap(topic: nil, searcher: nil) == nil)
    }
}
