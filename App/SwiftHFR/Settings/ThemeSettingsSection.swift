import HFRModels
import SwiftUI

// Port of HFRswift/Swift/AppSettingsView.swift (`themeSection`, `:421-466` @ 87fe0d1c): the same four rows and value display; the
// labels, options, ranges and steps are `ThemeSettingsSpec`'s. Inline in Réglages after the display rows (legacy's `body`,
// `:587-589`, puts it right after « Général »).
// Difference: the sliders apply on release (#1211, `DraftSlider`); their value follows the finger.
/// Réglages › « Thème » (#1900): « Changement de thème », « Luminosité du thème » when manual, the accent hue and the dark-theme
/// brightness, applied live to every screen and the reader.
struct ThemeSettingsSection: View {
    @Environment(ThemeSettingsModel.self) private var theme
    // The sliders' values while a finger is down (#1211): the model, the store and the app behind get the final one on release.
    @State private var hueDraft = SliderDraft<Double>()
    @State private var brightnessDraft = SliderDraft<Double>()

    var body: some View {
        @Bindable var theme = theme
        let hue = hueDraft.shown(saved: theme.accentHue)
        let brightness = brightnessDraft.shown(saved: theme.darkBrightness)
        ThemedSection(verbatim: ThemeSettingsSpec.sectionTitle) {
            Picker(ThemeSettingsSpec.autoThemeLabel, selection: $theme.autoTheme) {
                ForEach(ThemeSettingsSpec.autoThemeModes, id: \.self) { mode in
                    Text(ThemeSettingsSpec.title(of: mode)).tag(mode)
                }
            }
            if ThemeSettingsSpec.showsManualTheme(for: theme.autoTheme) {
                Picker(ThemeSettingsSpec.manualThemeLabel, selection: $theme.manualTheme) {
                    ForEach(ThemeSettingsSpec.manualThemes, id: \.self) { variant in
                        Text(ThemeSettingsSpec.title(of: variant)).tag(variant)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent(ThemeSettingsSpec.hueLabel) {
                    Text(hue, format: .number.precision(.fractionLength(2)))
                }
                .accessibilityHidden(true) // the slider below speaks both
                DraftSlider(
                    draft: $hueDraft, saved: theme.accentHue, range: ThemeSettingsSpec.hueRange, step: ThemeSettingsSpec.hueStep
                ) { theme.accentHue = $0 }
                .tint(Color(hue: hue, saturation: 0.65, brightness: 1.0))
                .accessibilityLabel(ThemeSettingsSpec.hueLabel)
                .accessibilityValue(Text(hue, format: .number.precision(.fractionLength(2))))
            }
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent(ThemeSettingsSpec.brightnessLabel) {
                    Text(brightness, format: .percent.precision(.fractionLength(0)))
                }
                .accessibilityHidden(true)
                DraftSlider(
                    draft: $brightnessDraft, saved: theme.darkBrightness,
                    range: ThemeSettingsSpec.brightnessRange, step: ThemeSettingsSpec.brightnessStep
                ) { theme.darkBrightness = $0 }
                .accessibilityLabel(ThemeSettingsSpec.brightnessLabel)
                .accessibilityValue(Text(brightness, format: .percent.precision(.fractionLength(0))))
            }
        }
    }
}
