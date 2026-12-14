import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// #1842: the Legacy theme is legacy's look to the letter (THEMES.md §3): no « Style du thème clair », and a footer under its
/// section that says so.
@MainActor
struct LegacyBareThemeTests {
    private static func source(_ file: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Settings/\(file)")
        return try String(contentsOf: url, encoding: .utf8)
    }

    // MARK: « Style du thème clair »

    /// Legacy draws legacy's white whatever « Doux » is stored; the stored value stays, decodable, unused.
    @Test func legacyDrawsWhiteWhateverTheStoredLightStyleAndTheValueStays() {
        let store = InMemorySettingsStore.holdingLegacyTheme(["theme_light_style": .int(LightStyle.doux.rawValue)])
        let model = ThemeSettingsModel(store: store)
        #expect(model.theme.isLegacy && model.lightStyle == .doux)
        let legacy = model.appearance
        #expect(legacy.lightStyle == .blanc)
        #expect(legacy.lightScreenBackground == nil && legacy.lightListColors == nil && legacy.lightSurfaces.isEmpty)
        #expect(store.value(for: SettingKey.lightStyle) == .doux, "the stored value was never rewritten")
    }

    @Test func noModeOffersTheLightStyle() throws {
        for mode in ThemeSettingsModel.Mode.allCases {
            #expect(!mode.controls.map { "\($0)" }.contains("lightStyle"), "\(mode)")
        }
        let text = try Self.source("ThemeSettingsView.swift")
        #expect(!text.contains("Style du thème clair"), "the picker is gone from the screen")
    }

    // MARK: Footers

    @Test func theLegacySectionHasItsFooter() throws {
        #expect(ThemeSettingsView.legacyFooter == "Thème Legacy de HFR+, repris tel quel de l'ancienne app.")
        let view = try Self.source("ThemeSettingsView.swift")
        let section = try #require(view.range(of: "ThemedSection(\"Legacy\") {")).upperBound
        let footer = try #require(view.range(of: "Self.legacyFooter", range: section..<view.endIndex)).lowerBound
        let next = try #require(view.range(of: "ThemeGallery(scope: .others)")).lowerBound
        #expect(footer < next, "the footer is the Legacy section's")
    }
}
