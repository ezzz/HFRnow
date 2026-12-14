import Foundation
import HFRStorage
import Testing
@testable import SwiftHFR

/// #1466: one's own post marked itself with the same vivid accent bar as a quote. The bar is now a toned-down derived token
/// (`--me-bar`: the accent mixed into the page, more in light, less in dark), the quote's bars stay as they were. On screen
/// `reader-legacy.css` draws legacy's own 2 px accent bar over it (#1832); folding the two sheets is #1902.
struct OwnPostMarkerTests {
    private static func css() throws -> String {
        let url = try #require(Bundle.main.url(forResource: "reader", withExtension: "css"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    private static func mix(_ accent: ThemeColor, weight: Double, into page: ThemeColor) -> ThemeColor {
        ThemeColor(
            red: accent.red * weight + page.red * (1 - weight),
            green: accent.green * weight + page.green * (1 - weight),
            blue: accent.blue * weight + page.blue * (1 - weight)
        )
    }

    /// The rule of the own post's bar: the header's and the content's left borders take `--me-bar`, in the 2 px width they had.
    @Test func theOwnPostBarsTakeTheTonedDownToken() throws {
        let css = try Self.css()
        #expect(css.contains(".message.me .header, .message.me .content { border-left-color: var(--me-bar); }"))
        #expect(css.contains("--me-bar: color-mix(in srgb, var(--action) 70%, var(--background));"))
        #expect(css.contains("--me-bar: color-mix(in srgb, var(--action) 80%, var(--background));"))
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

    /// Dark (default night accent over the legacy grey page, the lightest of the dark surfaces): the bar is darker than the accent
    /// and still 3:1 against the page (#1466, non-text contrast).
    @Test func theDarkBarIsDarkerThanTheAccentAndKeepsThreeToOne() {
        let background = ThemeColor(hex: 0x2E2F33)
        let accent = ThemeAppearance.standard.nightAccent
        let bar = Self.mix(accent, weight: 0.80, into: background)
        #expect(bar.contrast(with: background) >= 3, "dark bar \(bar.contrast(with: background))")
        #expect(bar.contrast(with: background) < accent.contrast(with: background))
    }

    /// Light: the bar is lighter than the accent (less contrast with the white page). That is the operator's choice and a documented
    /// exception to 3:1 (#1466): the marker is decorative, the tint, the ring and the pseudo header carry the information.
    @Test func theLightBarIsLighterThanTheAccent() {
        let background = ThemeColor(hex: 0xFFFFFF)
        let accent = ThemeAppearance.standard.dayAccent
        let bar = Self.mix(accent, weight: 0.70, into: background)
        #expect(bar.contrast(with: background) < accent.contrast(with: background))
    }
}
