import Foundation
@testable import SwiftHFR
import Testing

/// The buttons of the formatting bar as legacy draws them (`formattingLabel(for:)`, `AnswerView.swift:1148-1184` @ 87fe0d1c, #2055), and
/// the image button of the row under it (`:1033-1035`).
struct FormattingGlyphTests {
    @Test func theTagsShowLegacysLettersAndSymbols() {
        #expect(BBCodeTag.allCases.map(\.glyph) == [
            .letters("G", size: 18), .letters("I", size: 18), .letters("S", size: 18),
            .symbol("strikethrough"), .symbol("eye.slash"), .symbol("quote.opening"), .symbol("link"),
            .letters("IMG", size: 11), .letters("CODE", size: 10)
        ])
    }

    /// The letters grow with the bar, in legacy's proportion to its 17 pt symbols.
    @Test func theLettersKeepLegacysProportion() {
        let metrics = ComposerBarMetrics(density: .regular, scale: TextScale(percent: 100))
        #expect(abs(metrics.letterSize(17) - metrics.glyphSize) < 0.001)
        #expect(abs(metrics.letterSize(11) / metrics.letterSize(18) - 11.0 / 18) < 0.001)
    }

    /// The button is named by the tag's label for VoiceOver, never by « G » or « IMG ».
    @Test func theButtonsKeepTheirSpokenNames() throws {
        let bar = try source("FormattingToolbar.swift")
        #expect(bar.contains("button(tag.label) { model.tap(.bbCode(tag)) } content: { BBCodeTagLabel(tag: tag, metrics: metrics) }"))
        #expect(bar.contains(".accessibilityLabel(label)"))
    }

    @Test func theImageButtonIsLegacysPhoto() throws {
        let row = try source("ComposerControlRow.swift")
        #expect(row.contains("button(\"Insérer image\", symbol: \"photo\""))
    }

    private func source(_ file: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Composer/\(file)")
        return try String(contentsOf: url, encoding: .utf8)
    }
}
