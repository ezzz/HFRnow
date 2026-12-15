import Foundation
@testable import SwiftHFR
import Testing

/// The read / unread line of the reader sheet (#807): legacy's `.separator1`, a 2 px solid line in both looks with no label and no
/// margin (`style-liste-light.css:134-136` @ 87fe0d1c; one sheet since #1902, no « Nouveau » chip).
struct ReaderSeparatorStyleTests {
    private func css() throws -> String {
        let url = try #require(Bundle.main.url(forResource: "reader", withExtension: "css"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The declarations of the first rule whose selector is exactly `selector`, whitespace collapsed.
    private func rule(_ selector: String, in css: String) throws -> String {
        let open = try #require(css.range(of: "\n\(selector) {"), "no rule for \(selector)")
        let close = try #require(css[open.upperBound...].range(of: "}"))
        return css[open.upperBound..<close.lowerBound].split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    @Test func bothLooksDrawLegacysTwoPixelSolidLine() throws {
        let sheet = try css()
        #expect(try rule(".separator1", in: sheet) == "margin: 0; border-top: 2px solid var(--separator-new);")
        #expect(!sheet.contains(".style-modern .separator1") && !sheet.contains(".style-classic .separator1"))
    }

    @Test func theLineIsStrongerThanTheQuietSeparator() throws {
        let sheet = try css()
        #expect(!(try rule(".separator1", in: sheet)).contains("var(--separator)"))
        #expect(sheet.contains("--separator-new: color-mix(in srgb, var(--secondary) 50%, transparent)"))
    }

    @Test func theLineHasNoChip() throws {
        let sheet = try css()
        #expect(!sheet.contains(".separator1::after") && !sheet.contains("content: \"Nouveau\""))
    }

    /// A guard rather than a test of the change: the line's markup stays the empty div the legacy builder wrote.
    @Test func theLineStaysTheEmptyDiv() throws {
        let html = TopicHTMLBuilder.document(for: readerPage(page: 3), token: 1, separatorAfter: 300)
        #expect(html.contains("<div class=\"separator1\"></div>"))
        #expect(!html.contains("Nouveau"))
    }
}
