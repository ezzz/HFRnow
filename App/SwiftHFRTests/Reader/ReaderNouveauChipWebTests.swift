import Foundation
import HFRModels
@testable import SwiftHFR
import Testing
import UIKit

/// #1681 in the real reader: the « Nouveau » chip uses no accent colour (the secondary grey on the page background, with the line's
/// own neutral border) and its text keeps 4.5:1, in light and dark, whatever accent hue the user picked.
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

    /// [contrast of the chip text on the chip's background, alpha of that background, chip text equals the accent, chip border
    ///  equals the accent, chip background equals the accent] (1 for true).
    private let probe = """
        \(ContrastProbe.helpers)
        const chip = getComputedStyle(document.querySelector('.separator1'), '::after');
        const accent = document.createElement('i');
        accent.style.color = 'var(--action)';
        document.body.appendChild(accent);
        const action = getComputedStyle(accent).color;
        accent.remove();
        const text = rgba(chip.color), back = rgba(chip.backgroundColor);
        const a = lum(text) + 0.05, b = lum(back.slice(0, 3)) + 0.05;
        return JSON.stringify([Math.max(a, b) / Math.min(a, b), back[3], chip.color === action ? 1 : 0,
                               chip.borderTopColor === action ? 1 : 0, chip.backgroundColor === action ? 1 : 0]);
        """

    @Test(arguments: ReaderNouveauChipWebTests.cases.indices)
    func theChipHasNoAccentAndKeepsItsContrast(index: Int) async {
        let (system, hue) = (Self.cases[index].system, Self.cases[index].hue)
        let (controller, recorder) = makeController(transport: imageTransport())
        recorder.window?.overrideUserInterfaceStyle = system
        let tint = hue / 360
        controller.theme = ThemeAppearance(
            dayAccent: ThemeAppearance.dayTint(hue: tint), nightAccent: ThemeAppearance.nightTint(hue: tint),
            darkBrightness: ThemeAppearance.defaultDarkBrightness,
            themeVariants: ThemeCatalog.bundled.themes.first(where: { $0.id == "swift" })?.variants // a gallery theme: #1832
        )
        controller.show(document(token: index + 1))
        guard await until({ recorder.ready == [index + 1] }) else { Issue.record("the reader did not answer"); return }
        let json = (try? await evaluate(probe, in: controller)) as? String ?? "[]"
        let seen = (try? JSONDecoder().decode([Double].self, from: Data(json.utf8))) ?? []
        #expect(seen.count == 5, "seen: \(json)")
        guard seen.count == 5 else { return }
        let context = "system \(system.rawValue), hue \(hue)"
        #expect(seen[0] >= 4.5, "the chip text's contrast: \(seen[0]) (\(context))")
        #expect(seen[1] == 1, "the chip hides the line behind it: background alpha \(seen[1]) (\(context))")
        #expect(seen[2] == 0 && seen[3] == 0 && seen[4] == 0, "an accent colour on the chip: \(seen[2...]) (\(context))")
    }
}
