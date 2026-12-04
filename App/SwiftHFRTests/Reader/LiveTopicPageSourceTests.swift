import Foundation
import HFRModels
import HFRNetwork
import HFRParsing
@testable import SwiftHFR
import Testing

/// The live source: the page the user opens goes through the account session (E25), then the LOT-030/033 parsers.
struct LiveTopicPageSourceTests {
    /// Captured topic pages of the LOT-001 corpus (anonymized), read from the engine's test fixtures.
    static func capture(_ name: String) throws -> Data {
        let captures = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Packages/HFRKit/Tests/HFRParsingTests/Fixtures/captures")
        return try Data(contentsOf: captures.appending(path: name))
    }

    /// Normalizer double: marks the content so the test sees which blocks went through it.
    struct MarkingNormalizer: MessageContentNormalizing {
        func normalize(contentHTML: String, pageURL: URL) throws(ParsingError) -> MessageContent {
            MessageContent(html: "<p>normalized \(contentHTML.utf8.count)</p>")
        }
    }

    private static let canonical = "https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_1.htm"

    @Test func theOpenedPageGoesThroughTheSessionAndIsParsed() async throws {
        let body = try Self.capture("R20-topic-p1-anon.html")
        let session = MockTransport { _ in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": "text/html; charset=utf-8"], url: url(Self.canonical), body: body)
        }
        let anonymous = MockTransport(replies: [])
        let source = LiveTopicPageSource(
            fetcher: PageFetcher(session: session, anonymous: anonymous), session: session, normalizer: MarkingNormalizer()
        )
        let page = try await source.page(for: ReaderTarget(source: .topic(readerTopic), page: 1, anchor: 5))
        let requests = await session.requests
        #expect(requests.count == 1)
        let expected = "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=28563&page=1"
        #expect(requests.first?.url.absoluteString.hasPrefix(expected) == true)
        #expect(await anonymous.requests.isEmpty)
        let blocks = try MessageBlockParser.blocks(in: try #require(String(data: body, encoding: .utf8)))
        #expect(page.messages.count == blocks.count)
        #expect(page.messages.map(\.numreponse) == blocks.map(\.numreponse))
        #expect(page.messages.allSatisfy { $0.content.html.hasPrefix("<p>normalized ") })
        #expect(page.topicID == readerTopic)
        #expect(page.currentPage == 1)
        #expect(!page.title.isEmpty)
    }

    @Test func aPollOnThePageReachesTheReaderPage() async throws {
        for (name, votable) in [("R32b-topic-poll-logged-in-not-voted.html", true), ("R33a-topic-poll-closed-anon.html", false)] {
            let body = try Self.capture(name)
            let page = try LiveTopicPageSource.parse(
                try #require(String(data: body, encoding: .utf8)), pageURL: url(Self.canonical), normalizer: MarkingNormalizer()
            )
            let poll = try #require(page.poll)
            if case .votable = poll.kind { #expect(votable) } else { #expect(!votable) }
        }
    }

    @Test func aPageWithoutPollHasNone() throws {
        let body = try Self.capture("R20-topic-p1-anon.html")
        let page = try LiveTopicPageSource.parse(
            try #require(String(data: body, encoding: .utf8)), pageURL: url(Self.canonical), normalizer: MarkingNormalizer()
        )
        #expect(page.poll == nil)
    }

    @Test func aMessageLinkAsksHFRForTheMessagesPageWithTheSession() async throws {
        struct Meta: Decodable { let url: String }
        let meta = try JSONDecoder().decode(Meta.self, from: try Self.capture("R25.meta.json"))
        let body = try Self.capture("R20-topic-p1-anon.html")
        let session = MockTransport { _ in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": "text/html; charset=utf-8"], url: url(Self.canonical), body: body)
        }
        let anonymous = MockTransport(replies: [])
        let source = LiveTopicPageSource(
            fetcher: PageFetcher(session: session, anonymous: anonymous), session: session, normalizer: MarkingNormalizer()
        )
        let target = try #require(ReaderTarget(link: meta.url))
        _ = try await source.page(for: target)
        // Exactly R25's request, through the account session; the page comes from where HFR redirects.
        #expect(await session.requests.map(\.url.absoluteString) == [meta.url])
        #expect(await session.requests.first?.method == .get)
        #expect(await anonymous.requests.isEmpty)
    }

    /// #1394: a target that carries the page HFR served asks for the other page at that canonical path, through the account
    /// session; the same target naming a message still asks `forum2.php` (R25: HFR picks the page).
    @Test func aTargetWithItsServedPageAsksTheCanonicalPath() async throws {
        let body = try Self.capture("R20-topic-p1-anon.html")
        let session = MockTransport { _ in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": "text/html; charset=utf-8"], url: url(Self.canonical), body: body)
        }
        let anonymous = MockTransport(replies: [])
        let source = LiveTopicPageSource(
            fetcher: PageFetcher(session: session, anonymous: anonymous), session: session, normalizer: MarkingNormalizer()
        )
        let served = url(Self.canonical)
        _ = try await source.page(for: ReaderTarget(source: .topic(readerTopic), page: 2, servedPage: served))
        _ = try await source.page(for: ReaderTarget(source: .topic(readerTopic), numreponse: 7, servedPage: served))
        #expect(await session.requests.map(\.url.absoluteString) == [
            "https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_2.htm",
            "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=28563&page=1&numreponse=7"
        ])
        #expect(await anonymous.requests.isEmpty)
    }

    /// LOT-137: a canonical link is read by the router; the session asks for the topic page itself (`forum2.php` with
    /// the catalogue's category), never for the path and query the link's author wrote.
    @Test func aCanonicalLinkIsFetchedAsItsTopicNeverAsWritten() async throws {
        let body = try Self.capture("R20-topic-p1-anon.html")
        let session = MockTransport { _ in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": "text/html; charset=utf-8"], url: url(Self.canonical), body: body)
        }
        let source = LiveTopicPageSource(
            fetcher: PageFetcher(session: session, anonymous: MockTransport(replies: [])), session: session,
            normalizer: MarkingNormalizer()
        )
        let target = try #require(ReaderTarget(link: "/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_1.htm?logout=1#t5"))
        let page = try await source.page(for: target)
        let sent = try #require(await session.requests.first?.url)
        #expect(await session.requests.count == 1)
        #expect(sent.host() == "forum.hardware.fr")
        #expect(sent.path() == "/forum2.php")
        #expect(!sent.absoluteString.contains("logout"))
        #expect(page.topicID == readerTopic)
    }

    /// A page that carries HFR's message instead of messages (a `.hop` notice, `R08-1`) shows that message.
    @Test func aNoticePageShowsHFRsMessage() throws {
        let html = try #require(String(data: try Self.capture("R08-1-list-cat13-owntopic1-empty.html"), encoding: .utf8))
        let page = try LiveTopicPageSource.parse(html, pageURL: url(Self.canonical), normalizer: LiveContentNormalizer())
        #expect(page.messages.isEmpty)
        #expect(page.notice?.isEmpty == false)
    }

    @Test func networkFailuresAreActionable() async {
        let session = MockTransport(replies: [.failure(.offline)])
        let source = LiveTopicPageSource(
            fetcher: PageFetcher(session: session, anonymous: session), session: session, normalizer: MarkingNormalizer()
        )
        await #expect(throws: ListLoadError.offline) {
            try await source.page(for: ReaderTarget(source: .topic(readerTopic)))
        }
    }

    /// The reader page of a capture, through the real LOT-030/033/034 chain.
    static func readerPage(of name: String) throws -> ReaderPage {
        let html = try #require(String(data: try capture(name), encoding: .utf8))
        return try LiveTopicPageSource.parse(html, pageURL: url(canonical), normalizer: LiveContentNormalizer())
    }

    /// The action links of LOT-031 reach the reader's messages, one set per block (R21 is logged in, R20 is not).
    @Test func messagesCarryTheirToolbarActions() throws {
        let loggedIn = try Self.readerPage(of: "R21-topic-p1-logged-in.html")
        #expect(loggedIn.messages.count == 40)
        #expect(loggedIn.messages.allSatisfy { $0.actions.quoteURL != nil })
        #expect(loggedIn.messages.contains { $0.actions.favoriteURL != nil })
        let visitor = try Self.readerPage(of: "R20-topic-p1-anon.html")
        #expect(visitor.messages.allSatisfy { $0.actions.quoteURL != nil && $0.actions.editURL == nil && $0.actions.alertURL == nil })
        #expect(visitor.pageURL == url(Self.canonical))
    }

    /// Issue #1650, review of #1654: whether HFR served the page to a member, from the search form's `hash_check` (non-empty
    /// logged in, empty anonymous); the locked pages differ from the open ones only by their missing form.
    @Test(arguments: [
        ("R21-topic-p1-logged-in.html", true), ("R122a-topic-locked-logged-in.html", true),
        ("R20-topic-p1-anon.html", false), ("R31-topic-locked-anon.html", false)
    ])
    func aPageKnowsWhetherItWasServedLoggedIn(_ name: String, servedLoggedIn: Bool) throws {
        let page = try Self.readerPage(of: name)
        #expect(page.servedLoggedIn == servedLoggedIn)
        #expect(!page.messages.isEmpty)
        #expect((page.answerURL != nil) == (name == "R21-topic-p1-logged-in.html"))
    }

    /// Real pages render their normalized content as body markup, inside the message's content element and nowhere else.
    @Test(arguments: [
        ("R22a-topic-middle-page-anon.html", nil), ("R26-topic-quotes-smileys-anon.html", "table class=\"citation\""),
        ("R27-topic-spoilers-anon.html", "table class=\"spoiler\""), ("R27b-topic-code-blocks-anon.html", "ol class=\"olcode\""),
        ("R28-topic-images-videos-anon.html", "class=\"hfrplusimg\""), ("R31-topic-locked-anon.html", nil)
    ] as [(String, String?)])
    func realPagesRenderTheirContentUnderTheContract(_ name: String, marker: String?) throws {
        let page = try Self.readerPage(of: name)
        #expect(!page.messages.isEmpty)
        let document = TopicHTMLBuilder.document(for: page, token: 1)
        let body = try #require(document.components(separatedBy: "<body").last)
        for message in page.messages {
            #expect(body.contains("<div class=\"content\">\(message.content.html)</div>"), "message \(message.numreponse)")
        }
        if let marker { #expect(body.contains(marker), "\(name) renders \(marker)") }
        #expect(!document.contains("<script"))
        #expect(!document.lowercased().contains("javascript:"))
        #expect(document.firstMatch(of: /<[a-z]+[^>]*\son[a-z]+\s*=/) == nil)
        #expect(document.firstMatch(of: /\sid="(?!t[0-9]+")/) == nil, "only the reader's own t<numreponse> ids")
    }

    /// Signatures (`R20`, `R21` carry them) follow `display_sig`: absent by default, in their own element when shown.
    @Test(arguments: ["R20-topic-p1-anon.html", "R21-topic-p1-logged-in.html"])
    func signaturesFollowTheSettingOnRealPages(_ name: String) throws {
        let page = try Self.readerPage(of: name)
        let signatures = page.messages.compactMap(\.content.signatureHTML)
        #expect(!signatures.isEmpty)
        let hidden = TopicHTMLBuilder.document(for: page, token: 1)
        #expect(!hidden.contains("<div class=\"signature\">"))
        let shown = TopicHTMLBuilder.document(for: page, token: 1, options: ReaderRenderOptions(showsSignatures: true))
        for signature in signatures {
            #expect(shown.contains("<div class=\"signature\">\(signature)</div>"))
        }
    }
}
