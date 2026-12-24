import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRParsing
import HFRStorage
@testable import SwiftHFR
import Testing

/// Where the reply composer comes from: the page's own answer link (`#repondre_form`). Where the reader goes after it is
/// `TopicReaderWriteFollowUpTests`.
@MainActor
struct ReplyEntryTests {
    @Test func theReplyIsOfferedOnlyWhenThePageHasAnAnswerForm() async {
        let pages = FakeTopicPages { target in answerPage(target.page) }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), title: "Sujet", source: pages)
        #expect(reader.replyTarget == nil)
        await reader.onAppear()
        #expect(reader.replyTarget == ReplyTarget(formURL: replyFormURL, topic: readerTopic))
        pages.handler = { target in answerPage(target.page, answerURL: nil) }
        await reader.refresh()
        #expect(reader.replyTarget == nil)
    }

    @Test func anAnswerLinkOnAnotherPortOffersNoReply() async {
        let other = url("https://forum.hardware.fr:8443/message.php?config=hfr.inc&cat=13&post=28563")
        let pages = FakeTopicPages { target in answerPage(target.page, answerURL: other) }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), title: "", source: pages)
        await reader.onAppear()
        #expect(reader.replyTarget == nil)
    }

    @Test func anAnswerLinkThatNamesAnotherTopicOffersNoReply() async {
        // `readerTopic` is 13/28563: another post, another category, no topic at all.
        let links = [
            "https://forum.hardware.fr/message.php?config=hfr.inc&cat=13&post=6510&page=5&p=1",
            "https://forum.hardware.fr/message.php?config=hfr.inc&cat=5&post=28563&page=5&p=1",
            "https://forum.hardware.fr/message.php?config=hfr.inc&page=5&p=1"
        ]
        for link in links {
            let pages = FakeTopicPages { target in answerPage(target.page, answerURL: url(link)) }
            let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), title: "", source: pages)
            await reader.onAppear()
            #expect(reader.page?.topicID == readerTopic)
            #expect(reader.replyTarget == nil)
        }
    }

    @Test func aPageThatNamesNoTopicOffersNoReply() async {
        let pages = FakeTopicPages { target in
            var served = answerPage(target.page)
            served.topicID = nil
            return served
        }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), title: "", source: pages)
        await reader.onAppear()
        #expect(reader.replyTarget == nil)
    }

    // MARK: Captured pages

    @Test func aLoggedInTopicPageGivesItsAnswerLink() throws {
        let body = try LiveTopicPageSourceTests.capture("R61d-public-topic-last-page-own-post.html")
        let html = try #require(String(data: body, encoding: .utf8))
        let page = try LiveTopicPageSource.parse(
            html, pageURL: url("https://forum.hardware.fr/hfr/Discussions/Sports/muscu-topic-gringalets-sujet_6510_30.htm"),
            normalizer: LiveTopicPageSourceTests.MarkingNormalizer()
        )
        let expected = "https://forum.hardware.fr/message.php?config=hfr.inc&cat=13&post=6510&page=30&p=1&subcat=430"
            + "&sondage=0&owntopic=0&new=0"
        #expect(page.answerURL?.absoluteString == expected)
        #expect(page.topicID == TopicID(category: .forum(13), topic: 6510))
        // The reader's guard against a link to another topic holds on the real page.
        #expect(HFRURL.topicID(in: expected) == page.topicID)
    }

    /// #1658: the last page of an open topic without a sub-category (`R1658a`, user1) carries the rewritten answer link
    /// `/hfr/apple/repondre-1711-513.htm`, which names no `cat` nor `post`: the reader took it for another topic's and offered
    /// no reply although the site and legacy do.
    @Test func aRewrittenAnswerLinkOfThePageOffersTheReply() async throws {
        let body = try LiveTopicPageSourceTests.capture("R1658a-topic-no-subcat-last-page-logged-in.html")
        let html = try #require(String(data: body, encoding: .utf8))
        let served = try LiveTopicPageSource.parse(
            html, pageURL: url("https://forum.hardware.fr/hfr/apple/unique-forum-released-sujet_1711_513.htm"),
            normalizer: LiveTopicPageSourceTests.MarkingNormalizer()
        )
        let topic = TopicID(category: .forum(25), topic: 1711)
        let pages = FakeTopicPages { _ in served }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(topic), page: 513), title: "", source: pages)
        await reader.onAppear()
        let link = url("https://forum.hardware.fr/hfr/apple/repondre-1711-513.htm#formulaire")
        #expect(reader.page?.answerURL == link)
        #expect(reader.replyTarget == ReplyTarget(formURL: link, topic: topic))
        let shown = ReaderReplyButton.Page(servedLoggedIn: served.servedLoggedIn, hasMessages: !served.messages.isEmpty,
                                           hasAnswerForm: served.answerURL != nil, hasReplyTarget: reader.replyTarget != nil)
        #expect(ReaderReplyButton.of(behavior: .forum, loggedIn: true, page: shown) == .active(symbol: "square.and.pencil"))
    }

    @Test(arguments: ["R20-topic-p1-anon.html", "R31-topic-locked-anon.html"])
    func aPageWithoutAnswerFormGivesNoLink(_ file: String) throws {
        let body = try LiveTopicPageSourceTests.capture(file)
        let html = try #require(String(data: body, encoding: .utf8))
        let page = try LiveTopicPageSource.parse(
            html, pageURL: url("https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_1.htm"),
            normalizer: LiveTopicPageSourceTests.MarkingNormalizer()
        )
        #expect(page.answerURL == nil)
    }

    // MARK: Live poster

    @Test func theLivePosterRefusesALinkOffTheForumWithoutARequest() async {
        let poster = LiveReplyPoster(session: HFRSession())
        await #expect(throws: PostingError.invalidFormURL) {
            try await poster.reply("texte", formURL: url("http://forum.hardware.fr/message.php?config=hfr.inc"))
        }
    }
}

/// Page `number` of 5 of `readerTopic` with the answer link of a logged-in page.
private func answerPage(_ number: Int, maxPage: Int = 5, answerURL: URL? = replyFormURL) -> ReaderPage {
    var page = readerPage(page: number, maxPage: maxPage)
    page.answerURL = answerURL
    return page
}
