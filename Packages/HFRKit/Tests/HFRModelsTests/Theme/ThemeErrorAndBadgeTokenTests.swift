import Foundation
import Testing
@testable import HFRModels

/// The optional `errorText` and `badgeOutline` tokens (#1659): a theme whose page or rows are too dark for the app's shared error
/// red and badge grey gives its own; a theme without them keeps the app's `AccessibleColors` values, so every other theme is
/// unchanged.
@Suite struct ThemeErrorAndBadgeTokenTests {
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

    @Test func bothTokensAreOptionalAndFallBackToTheAppsColours() throws {
        #expect(ThemeTokens.optionalNames.contains("errorText") && ThemeTokens.optionalNames.contains("badgeOutline"))
        let plain = try lightVariant { _ in }
        #expect(plain.errorText == nil && plain.badgeOutline == nil)
        #expect(plain.resolvedErrorText(inLight: true) == ThemeRGB(red: 176, green: 0, blue: 32))
        #expect(plain.resolvedErrorText(inLight: false) == ThemeRGB(red: 255, green: 130, blue: 122))
        #expect(plain.resolvedBadgeOutline(inLight: true) == ThemeRGB(red: 90, green: 90, blue: 96))
        #expect(plain.resolvedBadgeOutline(inLight: false) == ThemeRGB(red: 209, green: 209, blue: 214))
    }

    @Test func aThemesOwnValueReplacesTheFallbackInBothAppearancesAndInTheRules() throws {
        let own = try lightVariant {
            $0["errorText"] = "#500000"
            $0["badgeOutline"] = "#202020"
        }
        let error = try #require(ThemeRGB(hex: "#500000"))
        let badge = try #require(ThemeRGB(hex: "#202020"))
        #expect(own.errorText == error && own.badgeOutline == badge)
        for inLight in [true, false] {
            #expect(own.resolvedErrorText(inLight: inLight) == error && own.color(named: "errorText", inLight: inLight) == error)
            #expect(own.resolvedBadgeOutline(inLight: inLight) == badge && own.color(named: "badgeOutline", inLight: inLight) == badge)
        }
    }

    /// The rules check the theme's own value: one too light for its rows is refused, pair by pair.
    @Test func aThemesOwnValueIsHeldToTheContrastRules() throws {
        let faint = try lightVariant {
            $0["errorText"] = "#FF9999"
            $0["badgeOutline"] = "#CCCCCC"
        }
        let failures = Set(faint.contrastViolations(inLight: true).map { "\($0.rule.foreground)/\($0.rule.background)" })
        #expect(failures.isSuperset(of: ["errorText/surface", "errorText/background", "badgeOutline/surface", "badgeOutline/background"]))
        #expect(failures.allSatisfy { $0.hasPrefix("errorText/") || $0.hasPrefix("badgeOutline/") }, "\(failures.sorted())")
        #expect(throws: DecodingError.self) { try lightVariant { $0["errorText"] = "red" } }
    }

    /// #1659: OG gris is the forum's mid grey (`R728c`), which the shared red and badge grey fail on; its own tokens pass.
    @Test func ogGrisNeedsItsOwnTokensAndMeetsEveryRuleWithThem() throws {
        let catalog = ThemeCatalog(files: try ThemeDefinitionTests.bundledFiles())
        let theme = try #require(catalog.themes.first { $0.id == "og-gris" })
        guard case .single(let grey)? = theme.variants else {
            Issue.record("OG gris is a single variant")
            return
        }
        let error = try #require(grey.errorText)
        let badge = try #require(grey.badgeOutline)
        #expect(grey.contrastViolations(inLight: grey.isLight).isEmpty, "\(grey.contrastViolations(inLight: grey.isLight))")
        // Without them, the app's shared colours fail on the mid-grey page.
        #expect(ThemeRGB(red: 176, green: 0, blue: 32).contrast(with: grey.background) < 4.5)
        #expect(ThemeRGB(red: 90, green: 90, blue: 96).contrast(with: grey.background) < 4.5)
        for background in [grey.background, grey.surface, grey.resolvedAlternateCell, grey.selection] {
            #expect(error.contrast(with: background) >= 4.5 && badge.contrast(with: background) >= 4.5)
        }
    }
}
