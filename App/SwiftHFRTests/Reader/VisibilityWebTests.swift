import Foundation
import HFRModels
import HFRParsing
import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit
import WebKit

/// LOT-117 in the real web view, on content from captured pages (sanitized by LOT-034 as the app does): collapsed quotes and
/// messages open on a tap, and the tinted content is styled.
@MainActor
@Suite(.serialized)
struct VisibilityWebTests: ReaderWebTesting {
    private static let pageURL = url("https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_1.htm")

    /// The messages of a captured page, content sanitized and quotes read, as `LiveTopicPageSource` builds them.
    private static func captured(_ name: String) throws -> [ReaderMessage] {
        let data = try LiveTopicPageSourceTests.capture(name)
        return try LiveTopicPageSource.parse(
            try #require(String(data: data, encoding: .utf8)), pageURL: pageURL, normalizer: LiveContentNormalizer()
        ).messages
    }

    /// The first message with a quote by `author`; with `nested`, one that holds a quote inside a quote.
    private static func message(in capture: String, quoting author: String, nested: Bool = false) throws -> ReaderMessage {
        try #require(captured(capture).first { message in
            message.quotes.contains { $0.author == author } && (!nested || message.quotes.contains { $0.depth > 1 })
        })
    }

    private func show(
        _ messages: [ReaderMessage], policy: VisibilityPolicy, showsSignatures: Bool = false,
        theme: ThemeAppearance = .standard, style: UIUserInterfaceStyle = .unspecified
    ) async -> (ReaderWebController, ReaderWebRecorder) {
        let (controller, recorder) = makeController(transport: imageTransport())
        recorder.window?.overrideUserInterfaceStyle = style
        controller.theme = theme
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: messages)
        let options = ReaderRenderOptions(showsSignatures: showsSignatures, visibility: policy)
        controller.show(ReaderDocument(
            token: 1, html: TopicHTMLBuilder.document(for: page, token: 1, options: options), anchor: nil, keepsScrollPosition: false
        ))
        #expect(await until { recorder.ready == [1] })
        return (controller, recorder)
    }

    private func evaluate(_ script: String, _ controller: ReaderWebController) async throws -> Any? {
        try await evaluate(script, in: controller)
    }

    private func plain(
        _ author: String, _ number: Int, _ body: String = "<p>texte</p>", avatar: Bool = false
    ) -> ReaderMessage {
        ReaderMessage(
            numreponse: number, author: author, isDeleted: false, isContinuation: false,
            avatarURL: avatar ? url("https://forum-images.hardware.fr/avatars/a.png") : nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: body)
        )
    }

    // MARK: Quotes

    @Test func aBlockedQuoteOfACapturedPageShowsItsHeaderOnlyAndOpensOnATapWithoutFollowingAnyLink() async throws {
        let message = try Self.message(in: "R20-topic-p1-anon.html", quoting: "user4")
        let (controller, recorder) = await show([message], policy: VisibilityPolicy(blocklist: ["user4"]))
        let state = """
            const quote = document.querySelector('table.quote-blocked');
            return [quote.querySelector('b.s1').checkVisibility(), quote.querySelector('p').checkVisibility(),
                    quote.querySelector('a.cLink').checkVisibility(), quote.classList.contains('open')];
            """
        #expect(try await evaluate(state, controller) as? [Bool] == [true, false, false, false])
        // Collapsed: a tap opens the quote, even on a link of its body.
        _ = try await evaluate("document.querySelector('table.quote-blocked a.cLink').click(); return true;", controller)
        #expect(try await evaluate(state, controller) as? [Bool] == [true, true, true, true])
        #expect(recorder.links.isEmpty)
        // Open: a body link is a link again.
        _ = try await evaluate("document.querySelector('table.quote-blocked a.cLink').click(); return true;", controller)
        #expect(await until { recorder.links.count == 1 })
        #expect(try await evaluate(state, controller) as? [Bool] == [true, true, true, true])
        // A tap on the body text keeps it open; a tap on the header (not its link) closes it.
        _ = try await evaluate("document.querySelector('table.quote-blocked p').click(); return true;", controller)
        let stillOpen = try await evaluate("return document.querySelector('table.quote-blocked').classList.contains('open');", controller)
        #expect(stillOpen as? Bool == true)
        _ = try await evaluate("document.querySelector('table.quote-blocked b.s1').click(); return true;", controller)
        #expect(try await evaluate(state, controller) as? [Bool] == [true, false, false, false])
        // The header line is the control: a tap at its right end, away from the link and the arrow glyph, opens and closes it.
        let hit = """
            const quote = document.querySelector('table.quote-blocked');
            const rect = quote.querySelector('b.s1').getBoundingClientRect();
            const target = document.elementFromPoint(rect.right - 3, rect.top + rect.height / 2);
            const isHeader = target === quote.querySelector('b.s1');
            target.click();
            return [isHeader, quote.classList.contains('open')];
            """
        #expect(try await evaluate(hit, controller) as? [Bool] == [true, true])
        #expect(try await evaluate(hit, controller) as? [Bool] == [true, false])
    }

    @Test func aQuoteInsideABlockedQuoteHasNoArrowAndKeepsItsOwnHeader() async throws {
        let message = try Self.message(in: "R28-topic-images-videos-anon.html", quoting: "user4", nested: true)
        var policy = VisibilityPolicy(blocklist: ["user4"])
        policy.hidesBlockedPseudo = true
        let (controller, _) = await show([message], policy: policy)
        // Collapsed with the hide setting: the header reads "Citation masquée", without the pseudo.
        let collapsed = try await evaluate(
            """
            const header = document.querySelector('table.quote-blocked > * > tr > td > b.s1');
            return [getComputedStyle(header, '::before').content, header.querySelector('a').checkVisibility()];
            """, controller
        ) as? [Any]
        #expect(collapsed?.first as? String == "\"Citation masquée\"")
        #expect(collapsed?.last as? Bool == false)
        _ = try await evaluate("document.querySelector('table.quote-blocked > * > tr > td > b.s1').click(); return true;", controller)
        let nested = try await evaluate(
            """
            const outer = document.querySelector('table.quote-blocked');
            const inner = outer.querySelector('table');
            const header = inner.querySelector('b.s1');
            return [getComputedStyle(header, '::after').content, getComputedStyle(header, '::before').content,
                    header.checkVisibility(), inner.querySelector('p, td').checkVisibility(),
                    getComputedStyle(outer.querySelector('b.s1'), '::after').content];
            """, controller
        ) as? [Any]
        #expect(nested?[0] as? String == "none")
        #expect(nested?[1] as? String == "none")
        #expect(nested?[2] as? Bool == true)
        #expect(nested?[3] as? Bool == true)
        #expect((nested?[4] as? String)?.contains("\u{25B2}") == true)
    }

    /// A quote of R26's shape (one row, one cell) with text outside any element after the header, which no selector can hide.
    @Test func looseTextOfACollapsedQuoteTakesNoSpaceAndTheCellKeepsItsPadding() async throws {
        let quote = "<table class=\"citation\"><tr class=\"none\"><td><b class=\"s1\">"
            + "<a class=\"Topic\" href=\"/x#t1\">user4 a écrit :</a></b>"
            + "<br /><br />texte libre <i>en italique</i><p>paragraphe</p> et la suite du texte libre</td></tr></table>"
        let message = ReaderMessage(
            numreponse: 1, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil, dateText: "27-10-2026 10:00:00",
            editNote: nil, quotedByCount: nil, content: MessageContent(html: quote), quotes: [MessageQuote(author: "user4", depth: 1)]
        )
        let (controller, _) = await show([message], policy: VisibilityPolicy(blocklist: ["user4"]))
        let measure = """
            const cell = document.querySelector('table.quote-blocked td');
            const header = cell.querySelector('b.s1');
            const padding = parseFloat(getComputedStyle(cell).paddingTop);
            return [cell.getBoundingClientRect().height - header.getBoundingClientRect().height - 2 * padding, padding,
                    header.getBoundingClientRect().top - cell.getBoundingClientRect().top];
            """
        let collapsed = try #require(try await evaluate(measure, controller) as? [Double])
        #expect(abs(collapsed[0]) < 2) // nothing but the header and the padding: the loose text takes no line
        #expect(collapsed[1] > 4)
        _ = try await evaluate("document.querySelector('table.quote-blocked b.s1').click(); return true;", controller)
        let open = try #require(try await evaluate(measure, controller) as? [Double])
        #expect(open[0] > 20) // the loose text and the paragraph are there again
        // No jump: same padding, and the header stays where it was.
        #expect(abs(open[1] - collapsed[1]) < 1)
        #expect(abs(open[2] - collapsed[2]) < 1)
    }

    // MARK: Messages

    @Test func theQuoteOfMeAndOfAnAllowlistedAuthorStayOpenAndTinted() async throws {
        let message = try Self.message(in: "R20-topic-p1-anon.html", quoting: "user4")
        let policy = VisibilityPolicy(ownPseudo: "user4")
        let (controller, _) = await show([message], policy: policy)
        let quote = try await evaluate(
            """
            const probe = document.createElement('span');
            probe.style.color = 'var(--action)';
            document.body.append(probe);
            const mix = document.createElement('span');
            mix.style.backgroundColor = 'color-mix(in srgb, var(--action) 3%, transparent)';
            document.body.append(mix);
            const style = getComputedStyle(document.querySelector('table.quote-me'));
            return [style.backgroundColor === getComputedStyle(mix).backgroundColor, style.borderLeftWidth,
                    style.borderLeftColor, getComputedStyle(probe).color,
                    document.querySelector('table.quote-me p').checkVisibility()];
            """, controller
        ) as? [Any]
        #expect(quote?[0] as? Bool == true)
        #expect(quote?[1] as? String == "2px")
        #expect(quote?[2] as? String == quote?[3] as? String)
        #expect(quote?[4] as? Bool == true)
    }

    @Test func theQuoteOfAnAllowlistedAuthorIsTintedWithTheLoveColour() async throws {
        let message = try Self.message(in: "R20-topic-p1-anon.html", quoting: "user4")
        let (controller, _) = await show([message], policy: VisibilityPolicy(allowlist: ["user4"]))
        let quote = try await evaluate(
            """
            const probe = document.createElement('span');
            probe.style.color = 'var(--love-border)';
            document.body.append(probe);
            const mix = document.createElement('span');
            mix.style.backgroundColor = 'color-mix(in srgb, var(--love) 30%, transparent)';
            document.body.append(mix);
            const style = getComputedStyle(document.querySelector('table.quote-allowed'));
            return [style.backgroundColor === getComputedStyle(mix).backgroundColor, style.borderLeftWidth,
                    style.borderLeftColor, getComputedStyle(probe).color,
                    document.querySelector('table.quote-allowed p').checkVisibility(),
                    document.querySelectorAll('table.quote-me, table.quote-blocked').length];
            """, controller
        ) as? [Any]
        #expect(quote?[0] as? Bool == true)
        #expect(quote?[1] as? String == "2px")
        #expect(quote?[2] as? String == quote?[3] as? String)
        #expect(quote?[4] as? Bool == true)
        #expect((quote?[5] as? NSNumber)?.intValue == 0)
    }

    /// #1713: a stored love colour is what the page draws, light and dark: the header and content bars and the quote's in its border
    /// colour, the quote filled at 30 % of the tint (`MessagesView.swift:2849-2851` @ 87fe0d1c).
    @Test(arguments: [false, true])
    func aStoredLoveColourTintsTheAllowlistedAuthorsPostsAndQuotes(dark: Bool) async throws {
        var theme = ThemeAppearance.standard
        theme.dayLove = ThemeColor(red: 0.8, green: 1, blue: 0.8)
        theme.nightLove = ThemeColor(red: 0, green: 0, blue: 0.4)
        let quoting = try Self.message(in: "R20-topic-p1-anon.html", quoting: "user4")
        let (controller, _) = await show(
            [quoting, plain("user4", 1)], policy: VisibilityPolicy(allowlist: ["user4"]), theme: theme,
            style: dark ? .dark : .light
        )
        let tint = dark ? "rgb(0, 0, 102)" : "rgb(204, 255, 204)"
        let drawn = try await evaluate(
            """
            const mix = document.createElement('span');
            mix.style.backgroundColor = 'color-mix(in srgb, \(tint) 30%, transparent)';
            document.body.append(mix);
            const love = document.createElement('span');
            love.style.backgroundColor = 'var(--love)';
            document.body.append(love);
            const of = (selector) => getComputedStyle(document.querySelector(selector));
            return [String(of('table.quote-allowed').backgroundColor === getComputedStyle(mix).backgroundColor),
                    getComputedStyle(love).backgroundColor, of('table.quote-allowed').borderLeftColor,
                    of('.message.whitelist .header').borderLeftColor, of('.message.whitelist .content').borderLeftColor];
            """, controller
        ) as? [String]
        let border = dark ? "rgb(0, 0, 255)" : "rgb(0, 255, 0)"
        #expect(drawn == ["true", tint, border, border, border])
    }

    /// #2052, legacy's folded message (`LinkItem.m:270-287` @ 87fe0d1c): the avatar, the pseudo and ▼ alone; ▼ opens the ordinary
    /// message and takes the line away; ▲ folds it again. The rest of the line does nothing.
    @Test func aBlockedMessageIsOneLineThatItsArrowsOpenAndFold() async throws {
        let policy = VisibilityPolicy(blocklist: ["Troll"])
        let (controller, _) = await show([plain("Troll", 1, "<p>message masqué</p>"), plain("Inconnu", 2)], policy: policy)
        let state = """
            const article = document.querySelector('article.blocked');
            return ['.blocked-line', '.blocked-avatar', '.header', '.content'].map((s) => article.querySelector(s).checkVisibility());
            """
        #expect(try await evaluate(state, controller) as? [Bool] == [true, true, false, false])
        let line = try await evaluate("return document.querySelector('.blocked-line').textContent;", controller) as? String
        #expect(line == "Troll\u{25BC}")
        _ = try await evaluate("document.querySelector('.blocked-author').click(); return true;", controller)
        #expect(try await evaluate(state, controller) as? [Bool] == [true, true, false, false], "only the arrow opens")
        _ = try await evaluate("document.querySelector('[data-blocked=open]').click(); return true;", controller)
        #expect(try await evaluate(state, controller) as? [Bool] == [false, false, true, true])
        _ = try await evaluate("document.querySelector('[data-blocked=close]').click(); return true;", controller)
        #expect(try await evaluate(state, controller) as? [Bool] == [true, true, false, false])
    }

    /// Once open, a blocked message is laid out like any other.
    @Test func anOpenedBlockedMessageIsLaidOutLikeTheOthers() async throws {
        let messages = ["Troll", "Inconnu"].enumerated().map { index, author in
            var message = plain(author, index + 1)
            message.editNote = "\(author) le 27-10-2026"
            message.content.signatureHTML = "<i>signature</i>"
            return message
        }
        let (controller, _) = await show(messages, policy: VisibilityPolicy(blocklist: ["Troll"]), showsSignatures: true)
        _ = try await evaluate("document.querySelector('[data-blocked=open]').click(); return true;", controller)
        let layout = try await evaluate(
            """
            return Array.from(document.querySelectorAll('article')).flatMap((article) =>
                ['.header', '.content', '.content p', '.trailer', '.signature'].map((s) =>
                    article.querySelector(s).getBoundingClientRect().left));
            """, controller
        ) as? [Double]
        let measured = try #require(layout)
        #expect(measured.count == 10 && Array(measured.prefix(5)) == Array(measured.suffix(5)), "\(measured)")
    }

    @Test func hidingThePseudoRemovesItFromTheCollapsedLine() async throws {
        var policy = VisibilityPolicy(blocklist: ["Troll"])
        policy.hidesBlockedPseudo = true
        let (controller, _) = await show([plain("Troll", 1)], policy: policy)
        let line = try await evaluate("return document.querySelector('.blocked-line').textContent;", controller) as? String
        #expect(line == "\u{25BC}")
    }
}
