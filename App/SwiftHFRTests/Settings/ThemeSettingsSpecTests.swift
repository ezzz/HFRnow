import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// Réglages › « Thème » row for row against legacy (#1900): HFRswift/Swift/AppSettingsView.swift @ 87fe0d1c, `themeSection`
/// (`:421-466`), its options (`:140-148`) and defaults (`:14-18`, `:101-102`). The words and values are `ThemeSettingsSpec`'s;
/// the last two tests hold that `ThemeSettingsSection` draws them and nothing of its own.
struct ThemeSettingsSpecTests {
    @Test func theLabelsAreLegacys() {
        #expect(ThemeSettingsSpec.sectionTitle == "Thème")
        #expect(ThemeSettingsSpec.autoThemeLabel == "Changement de thème")
        #expect(ThemeSettingsSpec.manualThemeLabel == "Luminosité du thème")
        #expect(ThemeSettingsSpec.hueLabel == "Teinte d'accent")
        #expect(ThemeSettingsSpec.brightnessLabel == "Luminosité du thème sombre")
    }

    /// `:140-148`: the titles in legacy's order, each tagged with legacy's stored value (`auto_theme` 3 / 0, `theme` 0 / 1).
    @Test func theOptionsAreLegacysInLegacysOrderWithLegacysTags() {
        let autoThemes = ThemeSettingsSpec.autoThemeModes.map { ThemeSettingsSpec.title(of: $0) }
        #expect(autoThemes == ["Automatique (iOS)", "Manuel"])
        #expect(ThemeSettingsSpec.autoThemeModes.map(\.rawValue) == [3, 0])
        let manualThemes = ThemeSettingsSpec.manualThemes.map { ThemeSettingsSpec.title(of: $0) }
        #expect(manualThemes == ["Clair", "Sombre"])
        #expect(ThemeSettingsSpec.manualThemes.map(\.rawValue) == [0, 1])
        // Every value the keys can hold has its option: no stored value lands on a picker without a row.
        #expect(Set(ThemeSettingsSpec.autoThemeModes) == Set(AutoThemeMode.allCases))
        #expect(Set(ThemeSettingsSpec.manualThemes) == Set(ThemeVariant.allCases))
    }

    /// `:429`: « Luminosité du thème » only under « Manuel ».
    @Test func theManualThemeIsShownOnlyForManual() {
        #expect(ThemeSettingsSpec.showsManualTheme(for: .manual))
        #expect(!ThemeSettingsSpec.showsManualTheme(for: .system))
    }

    /// `:444` and `:455-459`: hue 0…1 by 0.001, brightness 0…150 % by 1 %, the same bound as the model's clamp.
    @Test func theSlidersHaveLegacysRangesAndSteps() {
        #expect(ThemeSettingsSpec.hueRange == 0...1)
        #expect(ThemeSettingsSpec.hueStep == 0.001)
        #expect(ThemeSettingsSpec.brightnessRange == 0...1.5)
        #expect(ThemeSettingsSpec.brightnessStep == 0.01)
        #expect(ThemeSettingsSpec.brightnessRange.upperBound == ThemeAppearance.maximumDarkBrightness)
    }

    /// `:14-18`, `:101-102`: what the section shows on an empty store, each default inside its slider's range.
    @Test @MainActor func theDefaultsAreLegacys() {
        let model = ThemeSettingsModel(store: InMemorySettingsStore())
        #expect(model.autoTheme == .system)
        #expect(model.manualTheme == .light)
        #expect(abs(model.accentHue - 190.0 / 360.0) < 1e-9)
        #expect(model.darkBrightness == 1)
        #expect(ThemeSettingsSpec.hueRange.contains(model.accentHue))
        #expect(ThemeSettingsSpec.brightnessRange.contains(model.darkBrightness))
        #expect(!ThemeSettingsSpec.showsManualTheme(for: model.autoTheme), "iOS's appearance by default: no manual picker")
    }

    private static func sectionSource() throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Settings/ThemeSettingsSection.swift")
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The view draws the spec: its rows read every label, option list, rule, range and step from it.
    @Test func theSectionDrawsTheSpec() throws {
        let text = try Self.sectionSource()
        for use in [
            "ThemedSection(verbatim: ThemeSettingsSpec.sectionTitle)",
            "Picker(ThemeSettingsSpec.autoThemeLabel, selection: $theme.autoTheme)",
            "ForEach(ThemeSettingsSpec.autoThemeModes", "Text(ThemeSettingsSpec.title(of: mode)).tag(mode)",
            "if ThemeSettingsSpec.showsManualTheme(for: theme.autoTheme)",
            "Picker(ThemeSettingsSpec.manualThemeLabel, selection: $theme.manualTheme)",
            "ForEach(ThemeSettingsSpec.manualThemes", "Text(ThemeSettingsSpec.title(of: variant)).tag(variant)",
            "LabeledContent(ThemeSettingsSpec.hueLabel)",
            "range: ThemeSettingsSpec.hueRange, step: ThemeSettingsSpec.hueStep",
            "LabeledContent(ThemeSettingsSpec.brightnessLabel)",
            "range: ThemeSettingsSpec.brightnessRange, step: ThemeSettingsSpec.brightnessStep"
        ] {
            #expect(text.contains(use), "ThemeSettingsSection lacks \(use)")
        }
    }

    /// No row of its own: the view's code (comments aside) has no string literal, so no label or option can drift from the spec.
    @Test func theSectionHasNoWordsOfItsOwn() throws {
        let code = try Self.sectionSource()
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? String(line) }
            .joined(separator: "\n")
        #expect(!code.contains("\""), "ThemeSettingsSection has a string literal: put it in ThemeSettingsSpec")
    }
}
