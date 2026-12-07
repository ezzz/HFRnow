import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit

/// #1617: the reader of Noël abusé shows the same drawn backdrop as the lists (`NoelAbuseBackdrop` on the screen's `background`,
/// the art at `NoelAbuseLayout.artOpacity`): the page, the web view and the strip under the page paint nothing over it, the quotes,
/// code and spoilers keep their own surfaces. Every other theme keeps its opaque page.
@MainActor
struct ReaderNoelBackdropTests {
    static let noelAbuse = ThemeAppearance.standard.applying(.noelAbuse)

    /// The theme's screen `background`, which the backdrop draws under its art.
    static func background() throws -> ThemeColor {
        ThemeColor(rgb: try #require(noelAbuse.themeVariants).dark.background)
    }

    private static func components(_ color: UIColor, dark: Bool = true) -> [CGFloat] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
            .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }

    @Test func noelAbusesReaderIsTransparentOverItsBackdrop() throws {
        let appearance = Self.noelAbuse
        #expect(appearance.themeDecorations == SeasonalTheme.noelAbuseDecorations)
        #expect(appearance.readerShowsBackdrop)
        for dark in [false, true] {
            #expect(Self.components(appearance.readerBackground, dark: dark)[3] == 0)
        }
        #expect(appearance.readerScript.contains("s.setProperty('--app-theme-page', 'transparent');"))
        // What stands in for the page (the refresh cover) is opaque: the screen's background under the art.
        let opaque = Self.components(appearance.readerOpaqueBackground)
        let background = try Self.background()
        #expect(opaque[3] == 1)
        #expect(abs(opaque[0] - background.red) < 0.002 && abs(opaque[1] - background.green) < 0.002)
        #expect(abs(opaque[2] - background.blue) < 0.002)
    }

    /// A gallery theme, Noël soft over Legacy, and Legacy keep their opaque page; a theme takes the transparency back off (a live
    /// switch from Noël abusé).
    @Test func everyOtherThemeKeepsItsOpaquePage() throws {
        let catalog = try ThemeFixtures.catalog()
        let model = ThemeSettingsModel(store: InMemorySettingsStore(), catalog: catalog)
        model.select(try #require(catalog.themes.first { $0.id == "test-theme" }))
        for appearance in [model.appearance, ThemeAppearance.standard, ThemeAppearance.standard.applying(.noelSoft)] {
            #expect(!appearance.readerShowsBackdrop)
            #expect(Self.components(appearance.readerBackground)[3] == 1)
            #expect(!appearance.readerScript.contains("'--app-theme-page', 'transparent'"))
        }
        #expect(model.appearance.readerScript.contains("s.removeProperty('--app-theme-page');"))
        // Spooktober's art stays on the lists only.
        #expect(!ThemeAppearance.standard.applying(.spooktoberAbuse).readerShowsBackdrop)
    }

    /// The colours under the reader's text where the page is transparent: the theme's background with a white pixel of the art
    /// at its opacity (the lightest), and with a black one (the darkest), as 0–255 channels.
    static func backdropExtremes() throws -> [[Double]] {
        let background = try background()
        let opacity = NoelAbuseLayout.artOpacity
        return [1.0, 0.0].map { art in
            [background.red, background.green, background.blue].map { (($0 * (1 - opacity)) + art * opacity) * 255 }
        }
    }
}

/// #1617, on the rendered page: Noël abusé's page paints nothing, and every text of a message keeps 4.5:1 over the lightest and
/// the darkest pixel of the art under it (the quotes, code and spoilers on their own surfaces, composited as the engine paints
/// them).
@MainActor
@Suite(.serialized)
struct ReaderNoelBackdropWebTests: ReaderWebTesting {
    /// The texts measured: body text, the header's date, a link, a quote's header and text, code and a spoiler.
    static let selectors = [
        "article.message .content p", "article.message .header .date", "article.message .content a",
        "table.citation b.s1", "table.citation p", "table.code li", "table.spoiler div.Topic"
    ]

    private func document(token: Int) -> ReaderDocument {
        let html = """
            <p>texte <a href="https://forum.hardware.fr/">lien</a></p>\
            <table class="citation"><tr class="none"><td><b class="s1">ami a écrit :</b><br><p>cité</p></td></tr></table>\
            <table class="code"><tr class="none"><td><b class="s1">Code :</b><br><ol class="olcode"><li>a</li></ol></td></tr></table>\
            <table class="spoiler"><tr class="none"><td><b class="s1Topic">Spoiler :</b><br><br>\
            <div class="Topic">caché</div></td></tr></table>
            """
        let message = ReaderMessage(
            numreponse: 1, author: "inconnu", isDeleted: false, isContinuation: false, avatarURL: nil,
            dateText: "27-10-2026 10:01:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: html)
        )
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: [message])
        return ReaderDocument(
            token: token, html: TopicHTMLBuilder.document(for: page, token: token), anchor: nil, keepsScrollPosition: false
        )
    }

    private struct Probe: Decodable {
        /// The background alpha of the page's root, body and message.
        var root: Double
        var body: Double
        var message: Double
        /// Per selector, its contrast over each base; nil when nothing matches.
        var ratios: [[Double]?]
    }

    private func probe(bases: [[Double]]) -> String {
        let encoder = JSONEncoder()
        let selectors = (try? encoder.encode(Self.selectors)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        let bases = (try? encoder.encode(bases)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        return """
            \(ContrastProbe.helpers)
            const over = (el, base) => {
                const layers = [];
                for (let e = el; e; e = e.parentElement) { layers.push(rgba(getComputedStyle(e).backgroundColor)); }
                let c = base.slice();
                for (const l of layers.reverse()) { c = c.map((v, i) => l[i] * l[3] + v * (1 - l[3])); }
                return c;
            };
            const ratioOver = (el, base) => {
                const bg = over(el, base), fg = rgba(getComputedStyle(el).color);
                const text = bg.map((v, i) => fg[i] * fg[3] + v * (1 - fg[3]));
                const a = lum(bg) + 0.05, b = lum(text) + 0.05;
                return Math.max(a, b) / Math.min(a, b);
            };
            return JSON.stringify({
                root: rgba(getComputedStyle(document.documentElement).backgroundColor)[3],
                body: rgba(getComputedStyle(document.body).backgroundColor)[3],
                message: rgba(getComputedStyle(document.querySelector('article.message')).backgroundColor)[3],
                ratios: \(selectors).map((s) => {
                    const e = document.querySelector(s);
                    return e ? \(bases).map((b) => ratioOver(e, b)) : null;
                })
            });
            """
    }

    @Test func theTextOfEveryBlockKeepsAAOverTheArt() async throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        // Noël abusé imposes the dark appearance (a single dark variant).
        recorder.window?.overrideUserInterfaceStyle = .dark
        controller.theme = ReaderNoelBackdropTests.noelAbuse
        // The web view's own fill and what shows past the page's ends: nothing over the backdrop.
        var alpha: CGFloat = 1
        controller.webView.backgroundColor?.getRed(nil, green: nil, blue: nil, alpha: &alpha)
        #expect(alpha == 0)
        alpha = 1
        controller.webView.underPageBackgroundColor?.getRed(nil, green: nil, blue: nil, alpha: &alpha)
        #expect(alpha == 0)
        controller.show(document(token: 1))
        guard await until({ recorder.ready == [1] }) else {
            Issue.record("the reader did not answer")
            return
        }
        let script = probe(bases: try ReaderNoelBackdropTests.backdropExtremes())
        var seen: Probe?
        _ = await until(async: {
            let json = (try? await self.evaluate(script, in: controller)) as? String ?? ""
            seen = try? JSONDecoder().decode(Probe.self, from: Data(json.utf8))
            return seen != nil
        })
        let result = try #require(seen)
        #expect(result.root == 0 && result.body == 0 && result.message == 0, "the page paints over the backdrop")
        for (selector, ratios) in zip(Self.selectors, result.ratios) {
            guard let ratios else {
                Issue.record("nothing matches \(selector)")
                continue
            }
            for ratio in ratios { #expect(ratio >= 4.5, "\(selector): \(ratio)") }
        }
    }
}
