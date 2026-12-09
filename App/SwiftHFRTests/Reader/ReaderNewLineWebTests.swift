import Foundation
import HFRModels
@testable import SwiftHFR
import Testing
import UIKit

/// #1681 in the real reader: between the last read message and the first new one the page drew two lines, the message's own bottom
/// rule and the « Nouveau » line right under it. Only the « Nouveau » line may show there, in the modern and the classic look, in
/// light and dark, at the default and an accessibility body size (the rules are in px: that axis pins it);
/// the other messages keep their rule.
@MainActor
@Suite(.serialized)
struct ReaderNewLineWebTests: ReaderWebTesting {
    private func document(token: Int, style: ThemeStyle) -> ReaderDocument {
        let messages = (1...3).map { number in
            ReaderMessage(
                numreponse: number, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "27-10-2026 10:0\(number):00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>texte</p>")
            )
        }
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: messages)
        let html = TopicHTMLBuilder.document(for: page, token: token, options: ReaderRenderOptions(style: style), separatorAfter: 1)
        return ReaderDocument(token: token, html: html, anchor: nil, keepsScrollPosition: false)
    }

    /// [bottom rule of the flag message, top rule of the line, top rule of the message after it, bottom rule of that message,
    ///  gap between the flag message's box and the line's box], all in px.
    private func measure(style: ThemeStyle, system: UIUserInterfaceStyle, bodySize: Int, token: Int) async -> [Double] {
        let (controller, recorder) = makeController(transport: imageTransport())
        useGalleryTheme(controller)
        recorder.window?.overrideUserInterfaceStyle = system
        controller.show(document(token: token, style: style))
        guard await until({ recorder.ready == [token] }) else { return [] }
        let probe = """
            document.documentElement.style.fontSize = '\(bodySize)px';
            const articles = document.querySelectorAll('article.message'), line = document.querySelector('.separator1');
            const css = (el) => getComputedStyle(el);
            return JSON.stringify([parseFloat(css(articles[0]).borderBottomWidth), parseFloat(css(line).borderTopWidth),
                                   parseFloat(css(articles[1]).borderTopWidth), parseFloat(css(articles[1]).borderBottomWidth),
                                   line.getBoundingClientRect().top - articles[0].getBoundingClientRect().bottom]);
            """
        let json = (try? await evaluate(probe, in: controller)) as? String ?? "[]"
        return (try? JSONDecoder().decode([Double].self, from: Data(json.utf8))) ?? []
    }

    /// Every look, appearance and body size (Swift Testing takes at most two argument lists): the token is the case's index.
    fileprivate struct Case: Sendable {
        let style: ThemeStyle
        let system: UIUserInterfaceStyle
        let bodySize: Int
    }

    nonisolated fileprivate static let cases: [Case] = [ThemeStyle.modern, .classic].flatMap { style in
        [UIUserInterfaceStyle.light, .dark].flatMap { system in [17, 40].map { Case(style: style, system: system, bodySize: $0) } }
    }

    @Test(arguments: ReaderNewLineWebTests.cases.indices)
    func onlyTheNouveauLineShowsAfterTheFlagMessage(index: Int) async {
        let (style, system, bodySize) = (Self.cases[index].style, Self.cases[index].system, Self.cases[index].bodySize)
        let token = index + 1
        let seen = await measure(style: style, system: system, bodySize: bodySize, token: token)
        #expect(seen.count == 5, "seen: \(seen)")
        guard seen.count == 5 else { return }
        let context = "\(style), system \(system.rawValue), body \(bodySize) px"
        #expect(seen[0] == 0, "the flag message keeps its bottom rule above the line: \(seen[0]) (\(context))")
        #expect(seen[1] == (style == .modern ? 2 : 1), "the line keeps its #807 thickness: \(seen[1]) (\(context))")
        #expect(seen[2] == 0, "the message after the line has no top rule: \(seen[2]) (\(context))")
        #expect(seen[3] == 1, "a message not followed by the line keeps its rule: \(seen[3]) (\(context))")
        #expect(seen[4] > 0, "the line sits below the flag message, with room for the chip: \(seen[4]) (\(context))")
    }
}
