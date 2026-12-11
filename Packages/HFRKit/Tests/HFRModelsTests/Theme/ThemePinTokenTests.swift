import Foundation
import Testing
@testable import HFRModels

/// The optional `pin` token (#1848, THEMES.md §3): the pinned-topic icon of a topic row. Absent, a fixed colour per appearance;
/// either way a graphical object held at 3:1 on `surface`, `alternateCell` and `selection` (WCAG 1.4.11).
@Suite struct ThemePinTokenTests {
    private func lightVariant(_ edit: (inout [String: Any]) -> Void) throws -> ThemeTokens {
        var json = try #require(try JSONSerialization.jsonObject(with: ThemeDefinitionTests.fixture("test-theme")) as? [String: Any])
        var variants = try #require(json["variants"] as? [String: Any])
        var light = try #require(variants["light"] as? [String: Any])
        edit(&light)
        variants["light"] = light
        json["variants"] = variants
        let theme = try JSONDecoder().decode(ThemeDefinition.self, from: JSONSerialization.data(withJSONObject: json))
        return try #require(theme.variants?.light)
    }

    @Test func pinIsOptionalAndFallsBackToAFixedColourPerAppearance() throws {
        #expect(ThemeTokens.optionalNames.contains("pin"))
        let plain = try lightVariant { _ in }
        #expect(plain.pin == nil)
        #expect(plain.resolvedPin(inLight: true) == ThemeRGB(red: 179, green: 38, blue: 30))
        #expect(plain.resolvedPin(inLight: false) == ThemeRGB(red: 242, green: 125, blue: 64))
        #expect(plain.color(named: "pin", inLight: true) == plain.resolvedPin(inLight: true))
    }

    @Test func aThemesOwnPinReplacesTheFallbackInBothAppearances() throws {
        let own = try lightVariant { $0["pin"] = "#7F1D1D" }
        let pin = try #require(ThemeRGB(hex: "#7F1D1D"))
        #expect(own.pin == pin)
        for inLight in [true, false] { #expect(own.resolvedPin(inLight: inLight) == pin) }
        #expect(throws: DecodingError.self) { try lightVariant { $0["pin"] = "red" } }
    }

    /// The rules hold the pin at 3:1, not the 4.5:1 of text, on every row background.
    @Test func thePinIsHeldAtThreeToOneOnEveryRowBackground() throws {
        let rules = ThemeTokens.contrastRules.filter { $0.foreground == "pin" }
        #expect(Set(rules.map(\.background)) == ["surface", "alternateCell", "selection"])
        #expect(rules.allSatisfy { $0.minimum == 3.0 })
        #expect(ThemeTokens.contrastRules.filter { $0.foreground != "pin" }.allSatisfy { $0.minimum == 4.5 })
        let faint = try lightVariant { $0["pin"] = "#FF9999" }
        let failures = Set(faint.contrastViolations(inLight: true).map { "\($0.rule.foreground)/\($0.rule.background)" })
        #expect(failures.contains("pin/surface"), "\(failures.sorted())")
        #expect(faint.contrastViolations(inLight: true).first { $0.rule.foreground == "pin" }?.description.hasSuffix("needs 3.0:1") == true)
    }

    /// Every bundled theme meets the pin rule with its own pin or the fallback; OG gris, whose mid-grey rows the fallback fails
    /// on, carries its own.
    @Test func everyBundledThemeKeepsItsPinReadableAndOGGrisCarriesItsOwn() throws {
        let catalog = ThemeCatalog(files: try ThemeDefinitionTests.bundledFiles())
        for theme in catalog.themes {
            #expect(theme.contrastViolations.isEmpty, "\(theme.id): \(theme.contrastViolations.map { "\($0.variant) \($0.violation)" })")
        }
        let gris = try #require(catalog.themes.first { $0.id == "og-gris" })
        guard case .single(let grey)? = gris.variants else {
            Issue.record("OG gris is a single variant")
            return
        }
        #expect(grey.pin != nil)
        for background in [grey.surface, grey.resolvedAlternateCell, grey.selection] {
            #expect(grey.resolvedPin(inLight: grey.isLight).contrast(with: background) >= 3.0)
        }
        // The fallback fails there: that is why the token exists.
        #expect(ThemeRGB(red: 179, green: 38, blue: 30).contrast(with: grey.surface) < 3.0)
    }
}
