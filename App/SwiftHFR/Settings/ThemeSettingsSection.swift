import HFRModels
import SwiftUI

// Port of HFRswift/Swift/AppSettingsView.swift (`themeSection`, `:421-466` @ 87fe0d1c): the same four rows, labels, ranges
// and value display, inline in Réglages after the display rows (legacy's `body`, `:587-589`, puts it right after « Général »).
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
        ThemedSection("Thème") {
            Picker("Changement de thème", selection: $theme.autoTheme) {
                Text("Automatique (iOS)").tag(AutoThemeMode.system)
                Text("Manuel").tag(AutoThemeMode.manual)
            }
            if theme.autoTheme == .manual {
                Picker("Luminosité du thème", selection: $theme.manualTheme) {
                    Text("Clair").tag(ThemeVariant.light)
                    Text("Sombre").tag(ThemeVariant.dark)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("Teinte d'accent") {
                    Text(hue, format: .number.precision(.fractionLength(2)))
                }
                .accessibilityHidden(true) // the slider below speaks both
                DraftSlider(draft: $hueDraft, saved: theme.accentHue, range: 0...1, step: 0.001) { theme.accentHue = $0 }
                    .tint(Color(hue: hue, saturation: 0.65, brightness: 1.0))
                    .accessibilityLabel("Teinte d'accent")
                    .accessibilityValue(Text(hue, format: .number.precision(.fractionLength(2))))
            }
            VStack(alignment: .leading, spacing: 8) {
                LabeledContent("Luminosité du thème sombre") {
                    Text(brightness, format: .percent.precision(.fractionLength(0)))
                }
                .accessibilityHidden(true)
                DraftSlider(
                    draft: $brightnessDraft, saved: theme.darkBrightness, range: 0...ThemeAppearance.maximumDarkBrightness, step: 0.01
                ) { theme.darkBrightness = $0 }
                .accessibilityLabel("Luminosité du thème sombre")
                .accessibilityValue(Text(brightness, format: .percent.precision(.fractionLength(0))))
            }
        }
    }
}
