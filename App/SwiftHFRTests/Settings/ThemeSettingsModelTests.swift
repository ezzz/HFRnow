import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing

/// The "Thème" settings (LOT-121) over the legacy keys: what an update from the legacy app shows, and what each change writes.
@MainActor
struct ThemeSettingsModelTests {
    @Test func emptyStoreShowsTheLegacyDefaults() {
        let model = ThemeSettingsModel(store: InMemorySettingsStore())
        // `AppSettingsView.swift:101-102` @ 87fe0d1c: « Automatique (iOS) », « Clair » kept for « Manuel ».
        #expect(model.autoTheme == .system)
        #expect(model.manualTheme == .light)
        #expect(model.preferredColorScheme == nil)
        #expect(abs(model.accentHue - 190.0 / 360.0) < 1e-9)
        #expect(model.darkBrightness == 1)
        #expect(model.appearance == .standard)
    }

    /// `expected`: the scheme forced, « none » when following iOS.
    @Test(arguments: [
        (AutoThemeMode.system.rawValue, 1, "none"),
        (AutoThemeMode.manual.rawValue, 0, "light"),
        (AutoThemeMode.manual.rawValue, 1, "dark")
    ])
    func theLegacyAppearanceKeysAreRead(autoTheme: Int, theme: Int, expected: String) {
        let store = InMemorySettingsStore(["auto_theme": .int(autoTheme), "theme": .int(theme)])
        let model = ThemeSettingsModel(store: store)
        #expect(model.autoTheme.rawValue == autoTheme)
        #expect(model.manualTheme.rawValue == theme)
        let shown = switch model.preferredColorScheme {
        case .light?: "light"
        case .dark?: "dark"
        default: "none"
        }
        #expect(shown == expected)
    }

    @Test func aManualThemeForcesItsSchemeAndSurvivesARelaunch() {
        let store = InMemorySettingsStore()
        let model = ThemeSettingsModel(store: store)
        model.autoTheme = .manual
        model.manualTheme = .dark
        #expect(model.preferredColorScheme == .dark)
        #expect(store.rawValue(forKey: "auto_theme") == .int(0))
        #expect(store.rawValue(forKey: "theme") == .int(1))
        // A relaunch reads the same store.
        #expect(ThemeSettingsModel(store: store).preferredColorScheme == .dark)

        model.manualTheme = .light
        #expect(ThemeSettingsModel(store: store).preferredColorScheme == .light)
        model.manualTheme = .dark
        model.autoTheme = .system
        #expect(store.rawValue(forKey: "auto_theme") == .int(3))
        // Following iOS keeps the manual variant, as legacy did.
        #expect(store.rawValue(forKey: "theme") == .int(1))
        #expect(ThemeSettingsModel(store: store).manualTheme == .dark)
        #expect(ThemeSettingsModel(store: store).preferredColorScheme == nil)
    }

    @Test func storedLegacyColoursAndBrightnessAreShown() {
        let store = InMemorySettingsStore([
            "theme_day_color_action": .string("{1.000, 0.350, 0.350, 1.000}"),
            "theme_night_color_action": .string("{0.200, 0.400, 0.600, 1.000}"),
            "theme_night_brightness": .double(0.4)
        ])
        let model = ThemeSettingsModel(store: store)
        // The slider shows the light accent's hue (red), whatever the dark accent holds.
        #expect(model.accentHue < 0.001)
        #expect(model.appearance.dayAccent == ThemeColor(red: 1, green: 0.35, blue: 0.35))
        #expect(model.appearance.nightAccent == ThemeColor(red: 0.2, green: 0.4, blue: 0.6))
        #expect(model.darkBrightness == 0.4)
    }

    /// #1713: the love colours an older version stored reach the reader; the hue slider leaves them alone, as legacy's does
    /// (`AppSettingsView.swift:327-333` @ 87fe0d1c).
    @Test func storedLoveColoursAreReadAndKept() {
        let stored: [String: SettingRawValue] = [
            "theme_day_color_love": .string("{0.800, 1.000, 0.800, 1.000}"),
            "theme_night_color_love": .string("{0.100, 0.200, 0.300, 1.000}")
        ]
        let store = InMemorySettingsStore(stored)
        let model = ThemeSettingsModel(store: store)
        model.accentHue = 0
        #expect(model.appearance.dayLove == ThemeColor(red: 0.8, green: 1, blue: 0.8))
        #expect(model.appearance.nightLove == ThemeColor(red: 0.1, green: 0.2, blue: 0.3))
        for (key, value) in stored { #expect(store.rawValue(forKey: key) == value, "\(key)") }
    }

    /// Absent, empty, not four numbers, or not a string: legacy's default (`ThemeUserColorStore.loveColor`, `Common.swift:618-621`).
    @Test(arguments: [
        nil, .string(""), .string("rose"), .string("{1.000, 0.900, 0.960}"), .string("{1.000, a, 0.960, 1.000}"), .int(3)
    ] as [SettingRawValue?])
    func anAbsentOrUnreadableLoveColourIsLegacysDefault(value: SettingRawValue?) {
        let keys = ["theme_day_color_love", "theme_night_color_love"]
        let store = InMemorySettingsStore(value.map { value in Dictionary(uniqueKeysWithValues: keys.map { ($0, value) }) } ?? [:])
        let model = ThemeSettingsModel(store: store)
        #expect(model.appearance == .standard)
        for key in keys { #expect(store.rawValue(forKey: key) == value, "\(key) is left as it was") }
    }

    /// The super-favourite colours stay unread: legacy's Swift app tints those rows with a fixed orange
    /// (`AppThemePalette.superFavoriteBackgroundColor`, `Common.swift:901-904` @ 87fe0d1c).
    @Test func storedSuperFavouriteColoursChangeNothing() {
        let store = InMemorySettingsStore([
            "theme_day_color_superfavori": .string("{0.000, 1.000, 0.000, 1.000}"),
            "theme_night_color_superfavori": .string("{0.000, 1.000, 0.000, 1.000}")
        ])
        #expect(ThemeSettingsModel(store: store).appearance == .standard)
    }

    @Test func aHueChangeWritesBothAccentsInTheLegacyShape() {
        let store = InMemorySettingsStore()
        let model = ThemeSettingsModel(store: store)
        model.accentHue = 0
        // Legacy: day = hue, s 0.65, b 1; night = hue, s 0.70, b 0.95.
        #expect(store.rawValue(forKey: "theme_day_color_action") == .string("{1.000, 0.350, 0.350, 1.000}"))
        #expect(store.rawValue(forKey: "theme_night_color_action") == .string("{0.950, 0.285, 0.285, 1.000}"))
        #expect(ThemeSettingsModel(store: store).accentHue < 0.001)
    }

    @Test func outOfRangeValuesAreClampedBeforeTheyAreStored() {
        let store = InMemorySettingsStore(["theme_night_brightness": .double(9)])
        let model = ThemeSettingsModel(store: store)
        #expect(model.darkBrightness == 1.5)
        model.darkBrightness = -2
        #expect(model.darkBrightness == 0)
        #expect(store.rawValue(forKey: "theme_night_brightness") == .double(0))
        model.accentHue = 4
        #expect(model.accentHue == 1)
    }

    @Test func creatingTheModelWritesNothing() {
        let store = InMemorySettingsStore()
        _ = ThemeSettingsModel(store: store)
        for key in ["auto_theme", "theme", "theme_day_color_action", "theme_night_color_action", "theme_night_brightness",
                    "theme_day_color_love", "theme_night_color_love"] {
            #expect(store.rawValue(forKey: key) == nil, "\(key)")
        }
    }

    /// #1900: one rendering. A store an earlier build wrote with a gallery theme, a dark style and a light style shows Legacy's
    /// colours: those keys are not read, and nothing is written over them.
    @Test func theRemovedThemeKeysReadAsLegacy() {
        let removed: [String: SettingRawValue] = [
            "theme_id": .string("og-clair"), "theme_dark_style": .int(2), "theme_light_style": .int(1)
        ]
        for (key, value) in removed {
            let store = InMemorySettingsStore([key: value])
            let model = ThemeSettingsModel(store: store)
            #expect(model.appearance == .standard, "\(key)")
            #expect(model.preferredColorScheme == nil, "\(key)")
            #expect(store.rawValue(forKey: key) == value, "\(key) is left as it was")
        }
    }
}
