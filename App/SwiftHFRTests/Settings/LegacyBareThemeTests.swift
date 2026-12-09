import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// #1842: the Legacy theme is legacy's look to the letter (THEMES.md §3): no « Style du thème clair », no seasonal overlay, and a
/// footer under its section that says so.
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

    // MARK: Seasonal overlays

    @Test func underLegacyNothingIsSwitchedOnAndOverlaysAreSuppressed() {
        let clock = SeasonTestClock(10, 12, 2026)
        let store = InMemorySettingsStore()
        var legacy = true
        let model = clock.model(store: store, overlaysSuppressed: { legacy })
        #expect(model.sceneDidBecomeActive().isEmpty, "no arrival under Legacy")
        #expect(model.activeTheme == nil && model.pendingAlert == nil && !model.crossings.arrivalPending)
        #expect(model.suppressesOverlays && !model.drawsNoelSnow)
        // Another theme: the arrival and Noël soft come at the next activation.
        legacy = false
        #expect(!model.suppressesOverlays)
        #expect(model.sceneDidBecomeActive() == [.arrival(year: 2026, switchedOn: true, sleigh: true)])
        #expect(model.activeTheme == .noelSoft)
    }

    @Test func aSeasonalThemePickedByHandReplacesLegacyWhilePicked() {
        let clock = SeasonTestClock(10, 12, 2026)
        let model = clock.model(store: InMemorySettingsStore(), overlaysSuppressed: { true })
        model.sceneDidBecomeActive()
        model.select(.noelAbuse)
        #expect(model.drawnTheme == .noelAbuse && !model.suppressesOverlays && model.snowFalls)
        model.select(nil)
        #expect(model.drawnTheme == nil && model.suppressesOverlays)
    }

    @Test func theAppAsksTheThemeModelAndGatesTheCrossingLayers() throws {
        let app = try String(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/SwiftHFRApp.swift"), encoding: .utf8)
        #expect(app.contains("overlaysSuppressed: { theme.theme.isLegacy }"))
        let layers = try Self.source("Seasons/SeasonalDecorations.swift")
        for layer in ["NoelCrossingLayer", "NoelPackingLayer", "FeteNationaleLayer"] {
            let line = try #require(layers.split(separator: "\n").first { $0.contains("\(layer)(seasonal") })
            #expect(line.contains("!model.suppressesOverlays"), "\(layer) is gated")
        }
    }

    // MARK: Footers

    @Test func theLegacySectionHasItsFooterAndNoelSoftNoLongerTintsLegacy() throws {
        #expect(ThemeSettingsView.legacyFooter == "Thème Legacy de HFR+, repris tel quel de l'ancienne app : pas d'animation saisonnière.")
        let view = try Self.source("ThemeSettingsView.swift")
        let section = try #require(view.range(of: "ThemedSection(\"Legacy\") {")).upperBound
        let footer = try #require(view.range(of: "Text(Self.legacyFooter)", range: section..<view.endIndex)).lowerBound
        let next = try #require(view.range(of: "ThemeGallery(scope: .others)")).lowerBound
        #expect(footer < next, "the footer is the Legacy section's")
        let seasons = try Self.source("Seasons/SeasonalThemesSection.swift")
        #expect(!seasons.contains("accent rouge sur le thème Legacy"))
    }
}
