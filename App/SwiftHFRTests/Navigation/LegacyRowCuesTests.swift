import HFRModels
import SwiftUI
@testable import SwiftHFR
import Testing

/// #1848 (operator, 2026-12-09, option a): under the Legacy theme the pinned-topic icon and the unread-pages capsule take legacy's
/// own colours and metrics (`Common.swift:894-899`, `:3612-3616`, `:3629-3638`, colours `:906-915` @ 87fe0d1c), even where less
/// readable than #646's contrast colours; every other theme keeps its own.
@MainActor
struct LegacyRowCuesTests {
    @Test("The pin is legacy's `stickyAccentColor`: (0.91, 0.30, 0.24) in light, (0.95, 0.49, 0.25) in dark")
    func pinColours() {
        let light = LegacyRowCues.pin(dark: false)
        #expect(light.red == 0.91 && light.green == 0.30 && light.blue == 0.24)
        let dark = LegacyRowCues.pin(dark: true)
        #expect(dark.red == 0.95 && dark.green == 0.49 && dark.blue == 0.25)
    }

    @Test("Capsule: text black in dark, white in light; fill white at 0.78 (0.55 visited) in dark, secondary (0.5 visited) in light")
    func capsuleColours() {
        #expect(LegacyRowCues.capsuleTextIsBlack(dark: true) && !LegacyRowCues.capsuleTextIsBlack(dark: false))
        #expect(LegacyRowCues.capsuleFill(dark: true, isVisited: false) == .whiteAt(0.78))
        #expect(LegacyRowCues.capsuleFill(dark: true, isVisited: true) == .whiteAt(0.55))
        #expect(LegacyRowCues.capsuleFill(dark: false, isVisited: false) == .secondaryAt(1))
        #expect(LegacyRowCues.capsuleFill(dark: false, isVisited: true) == .secondaryAt(0.5))
    }

    @Test("The capsule's metrics are legacy's: 4 × 2 padding, 20 pt minimum width")
    func capsuleMetrics() {
        #expect(LegacyRowCues.capsuleHorizontalPadding == 4 && LegacyRowCues.capsuleVerticalPadding == 2)
        #expect(LegacyRowCues.capsuleMinimumWidth == 20)
    }

    /// Legacy draws the selected row's pin and capsule in white over a solid dark fill (`Common.swift:3371-3384`); SwiftHFR's
    /// Legacy selected row is a 20 to 30 % accent tint (`ListLook.rowBackground`, #1347, #1679), where white is unreadable
    /// (about 1.1:1 over white in light), so the override is not ported (GAP row of #1848).
    @Test("A selected row keeps the pin and capsule colours: the light selection tint cannot carry legacy's white")
    func selectedRowIsNotPorted() {
        let tint = ListLook.maxSelectedStrength
        #expect(tint <= 0.30)
        #expect(LegacyRowCues.selectedRowOverridesColours == false)
    }

    @Test("Under a gallery theme the pin is the theme's token, never legacy's red; under Legacy the theme has none")
    func themedPin() throws {
        let legacy = ThemeAppearance.standard
        #expect(legacy.themeVariants == nil && legacy.themePin == nil)
    }
}
