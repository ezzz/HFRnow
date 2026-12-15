import Foundation
import Testing
@testable import SwiftHFR

/// One's own post is marked as legacy marks it (#1832, one sheet since #1902): the header tint and the 2 px bar in the full accent,
/// `--color-action`, on its header and content (`style-liste-light.css:318-322, 606-612` @ 87fe0d1c). #1466's toned-down bar is gone
/// with the second sheet; the quote's bars stay as they were.
struct OwnPostMarkerTests {
    private static func css() throws -> String {
        let url = try #require(Bundle.main.url(forResource: "reader", withExtension: "css"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The own post's bars: 2 px in the full accent on the header and the content, no derived bar colour over them.
    @Test func theOwnPostBarsAreTheFullAccent() throws {
        let css = try Self.css()
        #expect(css.contains(".message.me .header, .message.whitelist .header { border-left: 2px solid var(--action); }"))
        #expect(css.contains(".message.me .content { background: color-mix(in srgb, var(--action) 3%, transparent);"
            + " border-left: 2px solid var(--action); }"))
        #expect(!css.contains("--me-bar"))
    }

    /// The quotes are the reference: their bars are untouched, and the own post's ring (not a bar) keeps the full accent.
    @Test func theQuoteBarsAndTheAvatarRingKeepTheirColours() throws {
        let css = try Self.css()
        #expect(css.contains("border: none; border-left: 2px solid var(--quote-border); background: transparent;"))
        let quoteMe = "table.quote-me { background: color-mix(in srgb, var(--action) 3%, transparent);"
            + " border-left: 2px solid var(--action); }"
        #expect(css.contains(quoteMe))
        #expect(css.contains(".message.me .avatar { box-sizing: border-box; border: 2px solid var(--action); }"))
    }
}
