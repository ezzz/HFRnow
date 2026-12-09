import Foundation
import HFRModels
@testable import SwiftHFR
import Testing
import UIKit

/// #1832: the Legacy theme's reader sheet, measured in the real reader (the contract is in `ReaderLegacySheetSourceTests`). Values
/// are `applyMessageStyleIfNeeded` (`MessagesView.swift:1822-1838` @ 87fe0d1c) and `messageClassicHeaderBackgroundCSS`
/// (`Common.swift:875-884`): classic ordinary header neutral grey in light and dark, modern untinted, paddings 8 / 0 px, the pseudo
/// 8 / 6 px down. A gallery theme keeps `reader.css` alone.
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
    private func measure(style: ThemeStyle, system: UIUserInterfaceStyle, gallery: Bool, token: Int) async -> [String] {
        let (controller, recorder) = makeController(transport: imageTransport())
        if gallery { controller.theme = ThemeAppearance.standard.applying(.noelAbuse) }
        recorder.window?.overrideUserInterfaceStyle = system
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
        let seen = await measure(style: .classic, system: system, gallery: false, token: system == .dark ? 22 : 21)
        #expect(seen.count == 3, "seen: \(seen)")
        guard seen.count == 3 else { return }
        #expect(seen[0] == grey, "classic header: \(seen[0]), legacy \(grey)")
        #expect(seen[1] == "8", "classic content padding top: \(seen[1])")
        #expect(seen[2] == "8", "classic pseudo top: \(seen[2])")
    }

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func theModernHeaderIsOnThePageWithTheContentFlushAndThePseudoSixPxDown(system: UIUserInterfaceStyle) async {
        let seen = await measure(style: .modern, system: system, gallery: false, token: system == .dark ? 24 : 23)
        #expect(seen.count == 3, "seen: \(seen)")
        guard seen.count == 3 else { return }
        #expect(seen[0] == "rgba(0, 0, 0, 0)", "modern header: \(seen[0])")
        #expect(seen[1] == "0", "modern content padding top: \(seen[1])")
        #expect(seen[2] == "6", "modern pseudo top: \(seen[2])")
    }

    /// A gallery theme draws `reader.css` alone: its classic header is not legacy's grey (it keeps the accent tint).
    @Test func aGalleryThemeKeepsItsOwnClassicHeader() async {
        let seen = await measure(style: .classic, system: .light, gallery: true, token: 25)
        #expect(seen.count == 3, "seen: \(seen)")
        guard seen.count == 3 else { return }
        #expect(seen[0] != "rgb(244, 244, 244)", "a gallery theme must not take legacy's grey: \(seen[0])")
    }
}
