@testable import SwiftHFR
import Testing

/// Réglages' section spacing: 14 pt regular, 8 pt compact (`AppSettingsView.swift:597` @ 87fe0d1c, #1849).
struct SettingsSectionSpacingTests {
    @Test func regularIsFourteen() {
        #expect(ListDensity.regular.settingsSectionSpacing == 14)
    }

    @Test func compactIsEight() {
        #expect(ListDensity.compact.settingsSectionSpacing == 8)
    }
}
