@testable import SwiftHFR
import Testing

/// Réglages' section spacing under Legacy: 14 pt regular, 8 pt compact (`AppSettingsView.swift:597` @ 87fe0d1c, #1849).
struct SettingsSectionSpacingTests {
    @Test func legacyRegularIsFourteen() {
        #expect(ListDensity.regular.settingsSectionSpacing(isLegacyTheme: true) == 14)
    }

    @Test func compactIsEightWhateverTheTheme() {
        #expect(ListDensity.compact.settingsSectionSpacing(isLegacyTheme: true) == 8)
        #expect(ListDensity.compact.settingsSectionSpacing(isLegacyTheme: false) == 8)
    }

    @Test func themedVariantKeepsTheSystemSpacingInRegularRows() {
        #expect(ListDensity.regular.settingsSectionSpacing(isLegacyTheme: false) == nil)
    }
}
