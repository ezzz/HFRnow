import HFRModels

/// What Réglages › « Thème » shows (#1900), in legacy's words and values: HFRswift/Swift/AppSettingsView.swift @ 87fe0d1c,
/// `themeSection` (`:421-466`), its options (`:140-148`) and defaults (`:14-18`, `:101-102`). `ThemeSettingsSection` draws
/// these and nothing else, so `ThemeSettingsSpecTests` holds the section row for row.
enum ThemeSettingsSpec {
    /// The section's header (`:422`).
    static let sectionTitle = "Thème"

    /// The first picker (`:423-427`) and its options in legacy's order, tagged with the `auto_theme` values (3, 0).
    static let autoThemeLabel = "Changement de thème"
    static let autoThemeModes: [AutoThemeMode] = [.system, .manual]

    /// The second picker (`:429-435`) and its options, tagged with the `theme` values (0, 1).
    static let manualThemeLabel = "Luminosité du thème"
    static let manualThemes: [ThemeVariant] = [.light, .dark]

    /// The accent hue slider (`:437-446`): 0…1, steps of 0.001, the value shown with two decimals.
    static let hueLabel = "Teinte d'accent"
    static let hueRange: ClosedRange<Double> = 0...1
    static let hueStep = 0.001

    /// The dark-theme brightness slider (`:448-464`): 0…150 %, steps of 1 %, always shown.
    static let brightnessLabel = "Luminosité du thème sombre"
    static let brightnessRange: ClosedRange<Double> = 0...1.5
    static let brightnessStep = 0.01

    /// The option's title in the « Changement de thème » picker (`:140-143`).
    static func title(of mode: AutoThemeMode) -> String {
        switch mode {
        case .system: "Automatique (iOS)"
        case .manual: "Manuel"
        }
    }

    /// The option's title in the « Luminosité du thème » picker (`:145-148`).
    static func title(of variant: ThemeVariant) -> String {
        switch variant {
        case .light: "Clair"
        case .dark: "Sombre"
        }
    }

    /// Whether « Luminosité du thème » is shown: only for « Manuel » (`:429`, `if autoTheme == autoThemeManual`).
    static func showsManualTheme(for mode: AutoThemeMode) -> Bool {
        mode == .manual
    }
}
