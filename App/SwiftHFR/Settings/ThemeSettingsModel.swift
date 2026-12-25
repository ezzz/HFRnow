import HFRModels
import HFRStorage
import Observation
import SwiftUI

// Port of HFRswift/Swift/AppSettingsView.swift ("Thème" section: applyThemeConfiguration, loadTintHueIfNeeded, applyTintHue,
// applyDarkThemeBrightness, `:204-219, 304-352` @ 87fe0d1c) and Common.swift (AppThemeResolver, AppThemeStore) @ 21173e77.
// Difference: creating the model writes nothing (legacy wrote the brightness default on first read).
/// The "Thème" settings, one instance for the whole app (`SwiftHFRApp` owns it): « Changement de thème » (follow iOS or manual),
/// « Luminosité du thème » (light or dark, when manual), the accent hue and the dark-theme brightness. Each value is read from its
/// legacy key at creation and written back on every change; `preferredColorScheme` and `appearance` are what the app root applies
/// to every screen and the reader (LOT-121). One rendering, Legacy's (#1900).
@MainActor
@Observable
final class ThemeSettingsModel {
    /// « Changement de thème » (`auto_theme`): « Automatique (iOS) » (3, the default) or « Manuel » (0)
    /// (`AppSettingsView.swift:140-143`).
    var autoTheme: AutoThemeMode {
        didSet {
            if autoTheme != oldValue { store.set(autoTheme, for: SettingKey.autoTheme) }
        }
    }
    /// « Luminosité du thème » (`theme`): « Clair » (0, the default) or « Sombre » (1), used when `autoTheme` is manual; kept when
    /// following iOS, as legacy's `setUsesSystemColorScheme` keeps it (`Common.swift:358-367`).
    var manualTheme: ThemeVariant {
        didSet {
            if manualTheme != oldValue { store.set(manualTheme, for: SettingKey.manualTheme) }
        }
    }
    /// Accent hue, 0...1; a change writes both accents (`applyTintHue`).
    var accentHue: Double {
        didSet {
            let clamped = Self.clamp(accentHue, to: 0...1)
            if clamped != accentHue { accentHue = clamped }
            guard accentHue != oldValue else { return }
            dayAccent = ThemeAppearance.dayTint(hue: accentHue)
            nightAccent = ThemeAppearance.nightTint(hue: accentHue)
            store.set(dayAccent, for: SettingKey.dayActionColor)
            store.set(nightAccent, for: SettingKey.nightActionColor)
        }
    }
    /// Dark surfaces' brightness, 0...1.5 (1 = unchanged).
    var darkBrightness: Double {
        didSet {
            let clamped = Self.clamp(darkBrightness, to: 0...ThemeAppearance.maximumDarkBrightness)
            if clamped != darkBrightness { darkBrightness = clamped }
            if darkBrightness != oldValue { store.set(darkBrightness, for: SettingKey.nightBrightness) }
        }
    }

    /// Accent of the light theme: the stored colour, which an older version may have set to any colour, or the default.
    private(set) var dayAccent: ThemeColor
    /// Accent of the dark theme.
    private(set) var nightAccent: ThemeColor
    /// The love colours an older version stored (`theme_day_color_love`, `theme_night_color_love`), or legacy's defaults when the key is
    /// absent or unreadable (`ThemeUserColorStore.loveColor`, `Common.swift:618-621` @ 87fe0d1c). Legacy's settings have no row for them.
    private let dayLove: ThemeColor
    private let nightLove: ThemeColor

    /// The scheme the app forces, or nil to follow iOS (`AppThemeResolver.preferredColorScheme`).
    var preferredColorScheme: ColorScheme? {
        switch autoTheme {
        case .system: nil
        case .manual: manualTheme == .dark ? .dark : .light
        }
    }
    /// The colours every screen and the reader use.
    var appearance: ThemeAppearance {
        ThemeAppearance(
            dayAccent: dayAccent, nightAccent: nightAccent, darkBrightness: darkBrightness, dayLove: dayLove, nightLove: nightLove
        )
    }

    @ObservationIgnored private let store: any SettingsStore

    /// Reads the current values from `store`; writes nothing.
    init(store: any SettingsStore) {
        self.store = store
        autoTheme = store.value(for: SettingKey.autoTheme)
        manualTheme = store.value(for: SettingKey.manualTheme)
        let storedDay = store.value(for: SettingKey.dayActionColor)
        dayAccent = storedDay ?? ThemeAppearance.standard.dayAccent
        nightAccent = store.value(for: SettingKey.nightActionColor) ?? ThemeAppearance.standard.nightAccent
        dayLove = store.value(for: SettingKey.dayLoveColor) ?? ThemeAppearance.defaultDayLove
        nightLove = store.value(for: SettingKey.nightLoveColor) ?? ThemeAppearance.defaultNightLove
        // The slider shows the hue of the light accent, as legacy's `resolvedTintHue` did.
        accentHue = storedDay?.hsb.hue ?? ThemeAppearance.defaultHue
        darkBrightness = Self.clamp(
            store.value(for: SettingKey.nightBrightness) ?? ThemeAppearance.defaultDarkBrightness,
            to: 0...ThemeAppearance.maximumDarkBrightness
        )
    }

    private static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return range.lowerBound }
        return min(max(value, range.lowerBound), range.upperBound)
    }
}

extension View {
    /// One appearance and one accent for every screen, sheets and the reader included (LOT-121). The scheme is set on the
    /// window, as legacy did (`HFRplusAppDelegate.m:392`), so presented sheets and the reader's `WKWebView`
    /// (`prefers-color-scheme`) read the same trait, and nil hands it back to iOS at once. The app root applies it once.
    func appTheme(_ theme: ThemeSettingsModel) -> some View {
        let appearance = theme.appearance
        let scheme = theme.preferredColorScheme
        return environment(theme)
            .environment(\.themeAppearance, appearance)
            .tint(appearance.accentColor)
            .background(WindowStyle(scheme: scheme, tint: appearance.accentUIColor))
    }
}

/// Sets the hosting window's `overrideUserInterfaceStyle` (`.unspecified` follows iOS) and its `tintColor`, which UIKit
/// chrome such as alerts reads, as legacy's app delegate did (`HFRplusAppDelegate.m:368, 392`).
private struct WindowStyle: UIViewRepresentable {
    let scheme: ColorScheme?
    let tint: UIColor

    final class Anchor: UIView {
        var style = UIUserInterfaceStyle.unspecified {
            didSet { apply() }
        }
        var accent: UIColor? {
            didSet { apply() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        private func apply() {
            guard let window else { return }
            window.overrideUserInterfaceStyle = style
            window.tintColor = accent
        }
    }

    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.isUserInteractionEnabled = false
        return anchor
    }

    func updateUIView(_ anchor: Anchor, context: Context) {
        anchor.accent = tint
        anchor.style = switch scheme {
        case .dark: .dark
        case .light: .light
        default: .unspecified
        }
    }
}

extension View {
    /// What every navigation container's root view carries (`ThemedNavigationStack`): the soft scroll-edge effect under its top bar.
    /// The screen keeps the system's background (#1900: no dark style, no theme fills it).
    func appScreenBackground() -> some View { modifier(AppScreenBackground()) }
}

private struct AppScreenBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            // #1120 (operator, 2026-11-18): every screen's top bar sits on Apple's soft scroll-edge effect, set once here because
            // every screen root carries this modifier. Measured: the automatic style draws a hard-edged frosted band 116 pt tall;
            // the soft one fades the content out toward the bar. No custom blur or material (#1070).
            .scrollEdgeEffectStyle(.soft, for: .top)
    }
}

/// A `NavigationStack` whose root view carries `appScreenBackground()`.
struct ThemedNavigationStack<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        NavigationStack { content.appScreenBackground() }
    }
}
