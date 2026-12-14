import Foundation
import HFRModels
@testable import SwiftHFR
import Testing
import UIKit

/// #1681 in the real reader, since #1900 under legacy's rule only (`reader-legacy.css`, #1832): the new-message line is legacy's
/// `.separator1`, a 2 px solid line with no « Nouveau » chip and no accent colour, in light and dark, whatever accent hue the user
/// picked (`style-liste-light.css:134-136` @ 87fe0d1c).
@MainActor
@Suite(.serialized)
struct ReaderNouveauChipWebTests: ReaderWebTesting {
    private func document(token: Int) -> ReaderDocument {
        let messages = (1...3).map { number in
            ReaderMessage(
                numreponse: number, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "27-10-2026 10:0\(number):00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>texte</p>")
            )
        }
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: messages)
        let html = TopicHTMLBuilder.document(for: page, token: token, separatorAfter: 1)
        return ReaderDocument(token: token, html: html, anchor: nil, keepsScrollPosition: false)
    }

    /// Every appearance and accent hue (Swift Testing takes at most two argument lists): the token is the case's index.
    fileprivate struct Case: Sendable {
        let system: UIUserInterfaceStyle
        let hue: Double
    }

    nonisolated fileprivate static let cases: [Case] = [UIUserInterfaceStyle.light, .dark].flatMap { system in
        [0.0, 60, 190, 300].map { Case(system: system, hue: $0) }
    }

    /// [the chip is drawn, the line's width in px, the line equals the accent] (1 for true).
    private let probe = """
        const line = getComputedStyle(document.querySelector('.separator1'));
        const chip = getComputedStyle(document.querySelector('.separator1'), '::after');
        const accent = document.createElement('i');
        accent.style.color = 'var(--action)';
        document.body.appendChild(accent);
        const action = getComputedStyle(accent).color;
        accent.remove();
        return JSON.stringify([chip.content === 'none' ? 0 : 1, parseFloat(line.borderTopWidth),
                               line.borderTopColor === action ? 1 : 0]);
        """

    @Test(arguments: ReaderNouveauChipWebTests.cases.indices)
    func theLineIsLegacysWithNoChipAndNoAccent(index: Int) async {
        let (system, hue) = (Self.cases[index].system, Self.cases[index].hue)
        let (controller, recorder) = makeController(transport: imageTransport())
        recorder.window?.overrideUserInterfaceStyle = system
        let tint = hue / 360
        controller.theme = ThemeAppearance(
            dayAccent: ThemeAppearance.dayTint(hue: tint), nightAccent: ThemeAppearance.nightTint(hue: tint),
            darkBrightness: ThemeAppearance.defaultDarkBrightness
        )
        controller.show(document(token: index + 1))
        guard await until({ recorder.ready == [index + 1] }) else { Issue.record("the reader did not answer"); return }
        let json = (try? await evaluate(probe, in: controller)) as? String ?? "[]"
        let seen = (try? JSONDecoder().decode([Double].self, from: Data(json.utf8))) ?? []
        #expect(seen.count == 3, "seen: \(json)")
        guard seen.count == 3 else { return }
        let context = "system \(system.rawValue), hue \(hue)"
        #expect(seen[0] == 0, "a « Nouveau » chip is drawn (\(context))")
        #expect(seen[1] == 2, "the line is \(seen[1]) px (\(context))")
        #expect(seen[2] == 0, "the line is the accent (\(context))")
    }
}
