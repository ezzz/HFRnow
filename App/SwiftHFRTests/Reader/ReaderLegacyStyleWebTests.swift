import Foundation
import HFRModels
@testable import SwiftHFR
import Testing
import UIKit

/// The legacy message look by default (#819), measured in the real reader. Values are the legacy ones at `87fe0d1c`:
/// body indent per style (`MessagesView.swift:1827`), 15 pt text through `UIFontMetrics(.body)` (`MessagesView.swift:3376-3381`,
/// `Common.swift:314-322`),
/// 2 px quote border without fill (`style-liste.css:329-334`), no paragraph margin (`style-liste.css:39-47`), 10 px under the
/// body (`style-liste-light.css:504-508`), grey silhouette when there is no avatar (`style-liste-light.css:203-205`).
@MainActor
@Suite(.serialized)
struct ReaderLegacyStyleWebTests: ReaderWebTesting {
    private func page(token: Int, style: ThemeStyle) -> ReaderDocument {
        let message = ReaderMessage(
            numreponse: 1, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil,
            content: MessageContent(html: """
                <table class="quote"><tr><td><b class="s1">cite :</b><p>cité</p></td></tr></table><p>un</p><p>deux</p>
                """)
        )
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: [message])
        let html = TopicHTMLBuilder.document(for: page, token: token, options: ReaderRenderOptions(style: style))
        return ReaderDocument(token: token, html: html, anchor: nil, keepsScrollPosition: false)
    }

    /// [body text size / root, indent of the body text minus the pseudo's left edge, quote border width, quote fill alpha,
    ///  gap between two paragraphs, padding under the body text, silhouette is drawn (1) and initials hidden (1)].
    private let probe = """
        const root = parseFloat(getComputedStyle(document.documentElement).fontSize);
        const content = document.querySelector('.content'), cs = getComputedStyle(content);
        const textLeft = content.getBoundingClientRect().left + parseFloat(cs.paddingLeft) + parseFloat(cs.borderLeftWidth);
        const author = document.querySelector('.author').getBoundingClientRect().left;
        const quote = getComputedStyle(document.querySelector('table.quote'));
        const alpha = quote.backgroundColor.startsWith('rgba') ? parseFloat(quote.backgroundColor.split(',')[3]) : 1;
        const paragraphs = document.querySelectorAll('.content > p');
        const gap = paragraphs[1].getBoundingClientRect().top - paragraphs[0].getBoundingClientRect().bottom;
        const avatar = getComputedStyle(document.querySelector('.avatar-default'));
        const silhouette = avatar.backgroundImage.includes('radial-gradient') && avatar.color === 'rgba(0, 0, 0, 0)';
        return JSON.stringify([parseFloat(cs.fontSize) / root, textLeft - author, parseFloat(quote.borderLeftWidth), alpha, gap,
                               parseFloat(cs.paddingBottom), silhouette ? 1 : 0]);
        """

    private func measure(style: ThemeStyle, token: Int) async -> [Double] {
        let (controller, recorder) = makeController(transport: imageTransport())
        recorder.window?.overrideUserInterfaceStyle = .light
        controller.show(page(token: token, style: style))
        guard await until({ recorder.ready == [token] }) else { return [] }
        let json = (try? await evaluate(probe, in: controller)) as? String ?? "[]"
        return (try? JSONDecoder().decode([Double].self, from: Data(json.utf8))) ?? []
    }

    @Test func theModernStyleIndentsTheBodyUnderThePseudoAndTightensEverything() async {
        let seen = await measure(style: .modern, token: 1)
        #expect(seen.count == 7, "seen: \(seen)")
        guard seen.count == 7 else { return }
        #expect(abs(seen[0] - 15.0 / 17.0) < 0.01, "text size ratio: \(seen[0])")
        #expect(abs(seen[1]) < 1.5, "body text left of the pseudo by \(seen[1]) px")
        #expect(seen[2] == 2, "quote border: \(seen[2])")
        #expect(seen[3] == 0, "quote fill alpha: \(seen[3])")
        #expect(seen[4] == 0, "gap between paragraphs: \(seen[4])")
        #expect(seen[5] == 10, "padding under the body: \(seen[5])")
        #expect(seen[6] == 1, "silhouette: \(seen[6])")
    }

    /// A quote nested in an opened blocklisted quote keeps the plain 4 px: the folded quote's cell padding is its own only.
    @Test func aQuoteNestedInAnOpenedBlockedQuoteKeepsThePlainPadding() async {
        let message = ReaderMessage(
            numreponse: 1, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil,
            content: MessageContent(html: """
                <table class="quote quote-blocked open"><tr><td><b class="s1">cite :</b>
                <table class="quote"><tr><td><p>imbriquée</p></td></tr></table></td></tr></table>
                """)
        )
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: [message])
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(ReaderDocument(
            token: 3, html: TopicHTMLBuilder.document(for: page, token: 3), anchor: nil, keepsScrollPosition: false
        ))
        #expect(await until { recorder.ready == [3] })
        let script = """
            const outer = getComputedStyle(document.querySelector('table.quote-blocked > tbody > tr > td'));
            const inner = getComputedStyle(document.querySelector('table.quote-blocked table.quote td'));
            return [parseFloat(outer.paddingTop), parseFloat(inner.paddingTop), parseFloat(inner.paddingLeft)];
            """
        let seen = (try? await evaluate(script, in: controller)) as? [Double] ?? []
        #expect(seen.count == 3 && seen[0] > 4 && seen[1] == 0 && seen[2] == 4, "padding: \(seen)")
    }

    /// #1678: the message header and margins at the default size, in legacy's px (values read at 87fe0d1c: avatar 30 px + 1 px border,
    /// pseudo 13 px bold, date 9 px, 38 px bar under 5 px, 10 px at the edges, text at 52 px, `style-liste-light.css:153-160, 164-175,
    /// 208-237, 577-582`, `MessagesView.swift:1827`). The page's own `rem` is measured, so every value is "px at a 17 px
    /// body": Dynamic Type and the in-app size scale all of them together.
    @Test func theHeaderAndTheMarginsAreLegacysAtTheDefaultSize() async {
        let (controller, recorder) = makeController(transport: imageTransport())
        recorder.window?.overrideUserInterfaceStyle = .light
        controller.show(page(token: 7, style: .modern))
        guard await until({ recorder.ready == [7] }) else { return }
        let script = """
            const root = parseFloat(getComputedStyle(document.documentElement).fontSize), k = 17 / root;
            const article = document.querySelector('article.message'), box = article.getBoundingClientRect();
            const rect = (selector) => document.querySelector(selector).getBoundingClientRect();
            const style = (selector) => getComputedStyle(document.querySelector(selector));
            const avatar = rect('.avatar-wrap'), content = rect('.content'), header = rect('.header');
            return JSON.stringify([avatar.width * k, (avatar.left - box.left) * k, (avatar.top - box.top) * k,
                                   parseFloat(style('.author').fontSize) * k, parseFloat(style('.author').fontWeight),
                                   parseFloat(style('.date').fontSize) * k, header.height * k,
                                   (content.top - box.top) * k, (content.left - box.left + parseFloat(style('.content').paddingLeft)) * k,
                                   (box.right - rect('.content p').right) * k]);
            """
        let seen = (try? await evaluate(script, in: controller)) as? String
        let values = (seen.flatMap { try? JSONDecoder().decode([Double].self, from: Data($0.utf8)) }) ?? []
        #expect(values.count == 10, "seen: \(seen ?? "nil")")
        guard values.count == 10 else { return }
        let expected: [(String, Double)] = [
            ("avatar size", 32), ("avatar left edge", 10), ("avatar top (1 rule + 5)", 6), ("pseudo size", 13), ("pseudo weight", 700),
            ("date size", 9), ("header (1 + 5 + 38)", 44), ("text top (1 + 5 + 38)", 44), ("text left (10 + 32 + 10)", 52),
            ("text right inset", 10)
        ]
        for (index, (name, want)) in expected.enumerated() {
            #expect(abs(values[index] - want) < 0.6, "\(name): \(values[index]), legacy \(want)")
        }
    }

    /// #1829 (after #1680): the ordinary header of the modern style has no tint under the Legacy theme (operator, 2026-12-09; legacy
    /// has none), 3 % under the Swift theme (`readerHeaderTint`) and 1 % under another gallery theme; the classic header keeps its 15 %
    /// and my own posts their 3 %, light and dark (#1832: Legacy's classic ordinary header is legacy's opaque grey, not the accent).
    /// The alpha is read from the computed colour.
    @Test(arguments: [UIUserInterfaceStyle.light, .dark], ["legacy", "gallery", "swift"])
    func theModernHeaderHasNoTintUnderLegacyAndTheOthersKeepTheirs(system: UIUserInterfaceStyle, theme: String) async {
        let messages = [("auteur", 1), ("moi", 2)].map { author, number in
            ReaderMessage(
                numreponse: number, author: author, isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>texte</p>")
            )
        }
        let readerPage = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: messages)
        let script = """
            const alpha = (el) => {
                const m = getComputedStyle(el).backgroundColor.match(/[\\d.]+/g);
                return getComputedStyle(el).backgroundColor === 'transparent' ? 0 : (m.length > 3 ? Number(m[m.length - 1]) : 1);
            };
            const headers = document.querySelectorAll('article.message .header');
            return JSON.stringify([alpha(headers[0]), alpha(headers[1])]);
            """
        let modern = [0.0, 0.01, 0.03][["legacy", "gallery", "swift"].firstIndex(of: theme) ?? 0]
        for (look, token, want) in [(ThemeStyle.modern, 11, [modern, 0.03]), (.classic, 12, [theme == "legacy" ? 1 : 0.15, 0.15])] {
            let (controller, recorder) = makeController(transport: imageTransport())
            if theme == "gallery" { controller.theme = ThemeAppearance.standard.applying(.noelAbuse) }
            if theme == "swift", let swift = ThemeCatalog.bundled.themes.first(where: { $0.id == "swift" }) {
                controller.theme = ThemeAppearance(
                    dayAccent: ThemeAppearance.dayTint(hue: ThemeAppearance.defaultHue),
                    nightAccent: ThemeAppearance.nightTint(hue: ThemeAppearance.defaultHue),
                    darkBrightness: ThemeAppearance.defaultDarkBrightness, themeVariants: swift.variants,
                    themeHeaderTint: swift.readerHeaderTint
                )
            }
            recorder.window?.overrideUserInterfaceStyle = system
            let options = ReaderRenderOptions(style: look, visibility: VisibilityPolicy(ownPseudo: "moi", allowlist: []))
            let shown = token + (system == .dark ? 10 : 0)
            let html = TopicHTMLBuilder.document(for: readerPage, token: shown, options: options)
            controller.show(ReaderDocument(token: shown, html: html, anchor: nil, keepsScrollPosition: false))
            guard await until({ recorder.ready == [shown] }) else { Issue.record("the reader did not answer"); continue }
            let json = (try? await evaluate(script, in: controller)) as? String ?? "[]"
            let seen = (try? JSONDecoder().decode([Double].self, from: Data(json.utf8))) ?? []
            #expect(seen.count == 2, "seen: \(json)")
            guard seen.count == 2 else { continue }
            #expect(abs(seen[0] - want[0]) < 0.002, "\(look) header, \(system.rawValue), \(theme): \(seen[0]), want \(want[0])")
            #expect(abs(seen[1] - want[1]) < 0.002, "\(look) own, \(system.rawValue), \(theme): \(seen[1]), want \(want[1])")
        }
    }

    // Legacy classic is the flat style: the body starts 10 px from the edge, as the header does, without the indent.
    @Test func theClassicStyleKeepsTheBodyFlat() async {
        let seen = await measure(style: .classic, token: 2)
        #expect(seen.count == 7, "seen: \(seen)")
        guard seen.count == 7 else { return }
        #expect(seen[1] < -20, "classic body must sit left of the pseudo, flat: \(seen[1])")
        #expect(abs(seen[0] - 15.0 / 17.0) < 0.01, "text size ratio: \(seen[0])")
        #expect(seen[2] == 2 && seen[3] == 0 && seen[4] == 0)
    }
}
