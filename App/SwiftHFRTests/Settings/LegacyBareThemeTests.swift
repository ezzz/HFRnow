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

    @Test func underLegacyTheArrivalIsTheAlertAloneAndNothingIsSwitchedOn() {
        let clock = SeasonTestClock(10, 12, 2026)
        let legacy = LegacyFlag(true)
        let model = clock.model(store: InMemorySettingsStore(), overlaysSuppressed: { legacy.isOn })
        #expect(model.sceneDidBecomeActive() == [.arrival(year: 2026, switchedOn: false, sleigh: false)])
        #expect(model.activeTheme == nil && !model.crossings.arrivalPending, "no automatic Noël soft, no sleigh")
        #expect(model.suppressesOverlays && !model.drawsNoelSnow)
        let scene = UUID()
        let alert = model.alert(for: scene, screen: .init())
        #expect(alert == .noelArrival(year: 2026), "shown to Legacy too")
        #expect(alert.map(model.title(for:)) == "Thème de Noël disponible")
        legacy.isOn = false
        #expect(!model.suppressesOverlays)
    }

    /// #1842: a Noël soft that an earlier build switched on by itself is dropped once under Legacy; a later hand pick sticks.
    @Test func aLegacyUserGoesBackToLegacyOnceAndALaterPickSticks() {
        let clock = SeasonTestClock(2, 12, 2026)
        let store = InMemorySettingsStore()
        // The earlier build: Noël soft switched on by itself, no restore flag.
        #expect(clock.model(store: store).sceneDidBecomeActive() == [.arrival(year: 2026, switchedOn: true, sleigh: true)])
        // The earlier build knew neither key: without the second reset `dropAutomaticOverLegacy` alone would do the drop.
        store.reset(SettingKey.seasonLegacyRestored)
        store.reset(SettingKey.seasonAutoSwitched(family: "noel", year: 2026))
        clock.move(to: 10, 12, 2026)
        let updated = clock.model(store: store, overlaysSuppressed: { true })
        #expect(updated.activeTheme == .noelSoft)
        #expect(updated.sceneDidBecomeActive() == [.restoredSilently(year: 2026)])
        #expect(updated.activeTheme == nil && updated.drawnTheme == nil)
        updated.select(.noelSoft)
        #expect(clock.model(store: store, overlaysSuppressed: { true }).sceneDidBecomeActive().isEmpty)
        #expect(clock.model(store: store, overlaysSuppressed: { true }).activeTheme == .noelSoft, "the pick sticks")
    }

    /// A Noël abusé picked by hand before the update is kept: only the family's soft theme, the one the scheduler switched on, goes.
    @Test func theOneTimeRestoreKeepsNoelAbuse() {
        let clock = SeasonTestClock(2, 12, 2026)
        let store = InMemorySettingsStore()
        let first = clock.model(store: store, overlaysSuppressed: { false })
        first.sceneDidBecomeActive()
        first.select(.noelAbuse)
        store.reset(SettingKey.seasonLegacyRestored)
        let model = clock.model(store: store, overlaysSuppressed: { true })
        #expect(model.sceneDidBecomeActive().isEmpty)
        #expect(model.activeTheme == .noelAbuse)
    }

    /// The scheduler records its switch-on; Legacy becoming the theme drops it at once, and a hand pick is never touched.
    @Test func legacyDropsWhatTheSchedulerSwitchedOnAndNeverAHandPick() {
        let clock = SeasonTestClock(2, 12, 2026)
        let store = InMemorySettingsStore()
        let legacy = LegacyFlag(false)
        let model = clock.model(store: store, overlaysSuppressed: { legacy.isOn })
        model.sceneDidBecomeActive()
        #expect(model.activeTheme == .noelSoft)
        #expect(store.value(for: SettingKey.seasonAutoSwitched(family: "noel", year: 2026)))
        legacy.isOn = true
        model.themeChanged()
        #expect(model.activeTheme == nil && model.drawnTheme == nil, "dropped when the theme becomes Legacy")
        #expect(!store.value(for: SettingKey.seasonAutoSwitched(family: "noel", year: 2026)))
        // A hand pick under Legacy sticks, through a theme change and an activation.
        model.select(.noelSoft)
        #expect(!store.value(for: SettingKey.seasonAutoSwitched(family: "noel", year: 2026)))
        model.themeChanged()
        model.sceneDidBecomeActive()
        #expect(model.activeTheme == .noelSoft)
    }

    /// Moving the switched-on family to the other theme by hand makes it a pick.
    @Test func pickingOverAnAutomaticSwitchMakesItAHandPick() {
        let clock = SeasonTestClock(2, 12, 2026)
        let store = InMemorySettingsStore()
        let legacy = LegacyFlag(false)
        let model = clock.model(store: store, overlaysSuppressed: { legacy.isOn })
        model.sceneDidBecomeActive()
        model.select(.noelAbuse)
        legacy.isOn = true
        model.themeChanged()
        #expect(model.activeTheme == .noelAbuse)
    }

    /// A soft theme the earlier build switched on over another theme is recorded as automatic at the first activation, so the later
    /// switch to Legacy drops it (the flag is already set then).
    @Test func anUnrecordedSoftThemeIsRecordedAndDroppedWhenLegacyComesLater() {
        let clock = SeasonTestClock(2, 12, 2026)
        let store = InMemorySettingsStore()
        clock.model(store: store).sceneDidBecomeActive()
        store.reset(SettingKey.seasonLegacyRestored)
        store.reset(SettingKey.seasonAutoSwitched(family: "noel", year: 2026))
        let legacy = LegacyFlag(false)
        let model = clock.model(store: store, overlaysSuppressed: { legacy.isOn })
        #expect(model.sceneDidBecomeActive().isEmpty)
        #expect(store.value(for: SettingKey.seasonAutoSwitched(family: "noel", year: 2026)))
        legacy.isOn = true
        model.themeChanged()
        #expect(model.activeTheme == nil && model.drawnTheme == nil)
    }

    @Test func anotherThemeKeepsItsSeasonalThemeAndTheFlagIsSetAnyway() {
        let clock = SeasonTestClock(2, 12, 2026)
        let store = InMemorySettingsStore()
        clock.model(store: store).sceneDidBecomeActive()
        store.reset(SettingKey.seasonLegacyRestored)
        let model = clock.model(store: store, overlaysSuppressed: { false })
        #expect(model.sceneDidBecomeActive().isEmpty)
        #expect(model.activeTheme == .noelSoft)
        #expect(store.value(for: SettingKey.seasonLegacyRestored))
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

    @Test func theLegacySectionHasItsFooterAndNoelFooterSaysTheHandPickIsRed() throws {
        #expect(ThemeSettingsView.legacyFooter == "Thème Legacy de HFR+, repris tel quel de l'ancienne app : pas d'animation saisonnière.")
        let view = try Self.source("ThemeSettingsView.swift")
        let section = try #require(view.range(of: "ThemedSection(\"Legacy\") {")).upperBound
        let footer = try #require(view.range(of: "Self.legacyFooter", range: section..<view.endIndex)).lowerBound
        let next = try #require(view.range(of: "ThemeGallery(scope: .others)")).lowerBound
        #expect(footer < next, "the footer is the Legacy section's")
        let seasons = try Self.source("Seasons/SeasonalThemesSection.swift")
        #expect(seasons.contains("accent rouge sur le thème Legacy choisi à la main"), "a hand-picked Noël soft is red over Legacy")
    }
}

/// The theme the seasonal model reads through its `@MainActor` closure: a reference, since a closure that captured a `var` and saw
/// it change after would be refused (« mutated after capture by sendable closure »).
@MainActor
private final class LegacyFlag {
    var isOn: Bool
    init(_ isOn: Bool) { self.isOn = isOn }
}
