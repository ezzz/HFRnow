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

    /// Legacy draws legacy's white whatever « Doux » is stored; the stored value survives and applies on another theme.
    @Test func legacyDrawsWhiteWhateverTheStoredLightStyleAndTheValueStays() {
        let store = InMemorySettingsStore.holdingLegacyTheme(["theme_light_style": .int(LightStyle.doux.rawValue)])
        let model = ThemeSettingsModel(store: store)
        #expect(model.theme.isLegacy && model.lightStyle == .doux)
        let legacy = model.appearance
        #expect(legacy.lightStyle == .blanc)
        #expect(legacy.lightScreenBackground == nil && legacy.lightListColors == nil && legacy.lightSurfaces.isEmpty)
        model.select(model.catalog.theme(id: "og-gris"))
        #expect(model.appearance.lightStyle == .doux, "another theme gets the stored style again")
        model.select(model.catalog.theme(id: "legacy"))
        #expect(model.appearance.lightStyle == .blanc)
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

    @Test func noSeasonalThemeIsDrawnWhileOverlaysAreSuppressedAndItComesBackAfter() {
        let clock = SeasonTestClock(10, 12, 2026)
        let store = InMemorySettingsStore()
        var suppressed = true
        let model = clock.model(store: store, overlaysSuppressed: { suppressed })
        model.sceneDidBecomeActive()
        #expect(model.activeTheme == .noelSoft, "the season goes on underneath")
        #expect(model.suppressesOverlays)
        #expect(model.drawnTheme == nil && !model.drawsNoelSnow && !model.snowFalls)
        suppressed = false
        #expect(model.drawnTheme == .noelSoft && model.drawsNoelSnow && model.snowFalls)
    }

    @Test func theArrivalAlertWaitsWhileOverlaysAreSuppressed() {
        let clock = SeasonTestClock(10, 12, 2026)
        var suppressed = true
        let model = clock.model(store: InMemorySettingsStore(), overlaysSuppressed: { suppressed })
        model.sceneDidBecomeActive()
        model.playArrivalSleigh()
        let scene = UUID()
        #expect(model.alert(for: scene, screen: .init()) == nil, "« Thème de Noël activé » over a theme that draws nothing")
        suppressed = false
        #expect(model.alert(for: scene, screen: .init()) == .noelArrival(year: 2026))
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
