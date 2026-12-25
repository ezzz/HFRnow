import Foundation
import HFRModels
@testable import SwiftHFR
import Testing
import UIKit

/// #1832: legacy's reader sheet (`reader.css`, one sheet since #1902), measured in the real reader (the contract is in
/// `ReaderLegacySheetSourceTests`). Values are `applyMessageStyleIfNeeded` (`MessagesView.swift:1822-1838` @ 87fe0d1c) and
/// `messageClassicHeaderBackgroundCSS`
/// (`Common.swift:875-884`): classic ordinary header neutral grey in light and dark, modern untinted, paddings 8 / 0 px, the pseudo
/// 8 / 6 px down.
@MainActor
@Suite(.serialized)
struct ReaderLegacySheetWebTests: ReaderWebTesting {
    private func page(token: Int, style: ThemeStyle) -> ReaderDocument {
        let message = ReaderMessage(
            numreponse: 1, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>texte</p>")
        )
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: [message])
        let html = TopicHTMLBuilder.document(for: page, token: token, options: ReaderRenderOptions(style: style))
        return ReaderDocument(token: token, html: html, anchor: nil, keepsScrollPosition: false)
    }

    /// [header background, content padding top / px, pseudo padding top / px], read once the page is ready.
    private func measure(
        style: ThemeStyle, system: UIUserInterfaceStyle, token: Int, theme: ThemeAppearance = .standard
    ) async -> [String] {
        let (controller, recorder) = makeController(transport: imageTransport())
        recorder.window?.overrideUserInterfaceStyle = system
        controller.theme = theme
        controller.show(page(token: token, style: style))
        guard await until({ recorder.ready == [token] }) else { return [] }
        let script = """
            const root = parseFloat(getComputedStyle(document.documentElement).fontSize), k = 17 / root;
            const style = (selector) => getComputedStyle(document.querySelector(selector));
            return JSON.stringify([style('.header').backgroundColor,
                                   String(Math.round(parseFloat(style('.content').paddingTop) * k * 10) / 10),
                                   String(Math.round(parseFloat(style('.byline').paddingTop) * k * 10) / 10)]);
            """
        let json = (try? await evaluate(script, in: controller)) as? String ?? "[]"
        return (try? JSONDecoder().decode([String].self, from: Data(json.utf8))) ?? []
    }

    @Test(arguments: [(UIUserInterfaceStyle.light, "rgb(244, 244, 244)"), (.dark, "rgb(30, 31, 34)")])
    func theClassicHeaderIsLegacysNeutralGreyAndTheTextStartsEightPxDown(system: UIUserInterfaceStyle, grey: String) async {
        let seen = await measure(style: .classic, system: system, token: system == .dark ? 22 : 21)
        #expect(seen.count == 3, "seen: \(seen)")
        guard seen.count == 3 else { return }
        #expect(seen[0] == grey, "classic header: \(seen[0]), legacy \(grey)")
        #expect(seen[1] == "8", "classic content padding top: \(seen[1])")
        #expect(seen[2] == "8", "classic pseudo top: \(seen[2])")
    }

    /// #1845: in dark the classic header follows « Luminosité du thème sombre » (`Common.swift:875-892` @ 87fe0d1c); in light, and in the
    /// modern style, the slider changes nothing.
    @Test(arguments: [
        (ThemeStyle.classic, UIUserInterfaceStyle.dark, "rgb(18, 19, 20)"), (.classic, .light, "rgb(244, 244, 244)"),
        (.modern, .dark, "rgba(0, 0, 0, 0)")
    ])
    func theClassicDarkHeaderFollowsTheDarkBrightness(style: ThemeStyle, system: UIUserInterfaceStyle, header: String) async {
        var theme = ThemeAppearance.standard
        theme.darkBrightness = 0.6
        let seen = await measure(style: style, system: system, token: 25, theme: theme)
        #expect(seen.first == header, "seen: \(seen)")
    }

    /// The 2 px bar of an own or whitelisted post is inside the text's inset (`reader.css`, the `- 2px` rule): the text starts at
    /// `--edge + --text-inset`, not 2 px further (carried from the review of #1841).
    @Test(arguments: [ThemeStyle.classic, .modern], ["moi", "ami"])
    func theBarOfAnOwnOrLovePostDoesNotMoveItsText(style: ThemeStyle, author: String) async throws {
        let message = ReaderMessage(
            numreponse: 1, author: author, isDeleted: false, isContinuation: false, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>texte</p>")
        )
        let readerPage = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: [message])
        let options = ReaderRenderOptions(style: style, visibility: VisibilityPolicy(ownPseudo: "moi", allowlist: ["ami"]))
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(ReaderDocument(
            token: 51, html: TopicHTMLBuilder.document(for: readerPage, token: 51, options: options),
            anchor: nil, keepsScrollPosition: false
        ))
        try #require(await until { recorder.ready == [51] })
        let script = """
            const article = document.querySelector('article.message'), content = article.querySelector('.content');
            const probe = document.createElement('div');
            probe.style.cssText = 'position: absolute; width: calc(var(--edge) + var(--text-inset))'; article.appendChild(probe);
            const inset = probe.getBoundingClientRect().width; probe.remove();
            const range = document.createRange(); range.selectNodeContents(content.querySelector('p'));
            const start = range.getBoundingClientRect().left - article.getBoundingClientRect().left;
            return JSON.stringify([parseFloat(getComputedStyle(content).borderLeftWidth), start - inset]);
            """
        let json = try #require(try await evaluate(script, in: controller) as? String)
        let seen = try JSONDecoder().decode([Double].self, from: Data(json.utf8))
        try #require(seen.count == 2)
        #expect(seen[0] == 2, "bar: \(seen[0])")
        #expect(abs(seen[1]) < 0.5, "the text is \(seen[1]) px off its inset")
    }

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func theModernHeaderIsOnThePageWithTheContentFlushAndThePseudoSixPxDown(system: UIUserInterfaceStyle) async {
        let seen = await measure(style: .modern, system: system, token: system == .dark ? 24 : 23)
        #expect(seen.count == 3, "seen: \(seen)")
        guard seen.count == 3 else { return }
        #expect(seen[0] == "rgba(0, 0, 0, 0)", "modern header: \(seen[0])")
        #expect(seen[1] == "0", "modern content padding top: \(seen[1])")
        #expect(seen[2] == "6", "modern pseudo top: \(seen[2])")
    }

    /// Legacy's rule is the header's 1 px top border in `textColor2`, none below the message (`style-liste-light.css:153-160`,
    /// `ThemeColors.m:251-257`); an own post keeps legacy's 2 px bar in the full accent (`:606-612`), one straight line: the
    /// header and the content span the same width (`:153-160, 308-326`).
    @Test(arguments: [(UIUserInterfaceStyle.light, "rgb(224, 224, 224)"), (.dark, "rgb(60, 60, 60)")])
    func theRuleIsLegacysGreyAtTheTopAndAnOwnPostHasTheAccentBar(system: UIUserInterfaceStyle, grey: String) async {
        let (controller, recorder) = makeController(transport: imageTransport())
        recorder.window?.overrideUserInterfaceStyle = system
        let message = ReaderMessage(
            numreponse: 1, author: "moi", isDeleted: false, isContinuation: false, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>texte</p>")
        )
        let readerPage = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: [message])
        let options = ReaderRenderOptions(visibility: VisibilityPolicy(ownPseudo: "moi", allowlist: []))
        let token = system == .dark ? 32 : 31
        controller.show(ReaderDocument(
            token: token, html: TopicHTMLBuilder.document(for: readerPage, token: token, options: options),
            anchor: nil, keepsScrollPosition: false
        ))
        guard await until({ recorder.ready == [token] }) else { return }
        let script = """
            const probe = document.createElement('i'); probe.style.color = 'var(--action)'; document.body.appendChild(probe);
            const action = getComputedStyle(probe).color; probe.remove();
            const style = (selector) => getComputedStyle(document.querySelector(selector));
            const header = style('.header'), content = style('.content');
            const article = style('article.message');
            const box = (selector) => document.querySelector(selector).getBoundingClientRect();
            const aligned = box('.header').left === box('.content').left && box('.header').right === box('.content').right;
            return JSON.stringify([header.borderTopWidth, header.borderTopColor, article.borderBottomWidth,
                                   header.borderLeftWidth, String(header.borderLeftColor === action ? 1 : 0),
                                   String(content.borderLeftColor === action ? 1 : 0), String(aligned ? 1 : 0)]);
            """
        let json = (try? await evaluate(script, in: controller)) as? String ?? "[]"
        let seen = (try? JSONDecoder().decode([String].self, from: Data(json.utf8))) ?? []
        #expect(seen == ["1px", grey, "0px", "2px", "1", "1", "1"], "seen: \(json)")
    }

    /// #1210 under Legacy: no message has a background of its own and `--surface-alt` no longer exists.
    @Test func noMessageHasATintOrASurfaceAltUnderLegacy() async {
        let messages = (1...3).map { number in
            ReaderMessage(
                numreponse: number, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "27-10-2026 10:0\(number):00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>texte</p>")
            )
        }
        let readerPage = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: messages)
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(ReaderDocument(
            token: 41, html: TopicHTMLBuilder.document(for: readerPage, token: 41), anchor: nil, keepsScrollPosition: false
        ))
        guard await until({ recorder.ready == [41] }) else { return }
        let script = """
            const alpha = (c) => (c === 'transparent' ? 0 : ((c.match(/[\\d.]+/g) || []).map(Number)[3] ?? 1));
            const articles = [...document.querySelectorAll('article.message')];
            const alt = getComputedStyle(document.documentElement).getPropertyValue('--surface-alt').trim();
            return JSON.stringify([articles.map((a) => alpha(getComputedStyle(a).backgroundColor)), alt === '' ? 0 : 1]);
            """
        let json = (try? await evaluate(script, in: controller)) as? String ?? ""
        #expect(json == "[[0,0,0],0]", "seen: \(json)")
    }
}
