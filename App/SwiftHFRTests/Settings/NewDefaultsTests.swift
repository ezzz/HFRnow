import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit

/// #1663 (operator, 2026-12-04) opened a device with nothing stored on « OG clair »; that default went with the theme gallery
/// (#1900): every device opens on legacy's theme settings, and one with a stored choice keeps it.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct NewDefaultsTests {
    // MARK: Theme

    /// Legacy's defaults (`AppSettingsView.swift:14-18, 101-103` @ 87fe0d1c): follow iOS, light when manual; nothing written.
    @Test func aFreshStoreOpensOnLegacysThemeAndWritesNothing() {
        let store = InMemorySettingsStore()
        let model = ThemeSettingsModel(store: store)
        #expect(model.autoTheme == .system && model.manualTheme == .light)
        #expect(model.appearance == .standard)
        for key in ["auto_theme", "theme", "theme_id"] {
            #expect(store.rawValue(forKey: key) == nil, "\(key)")
        }
    }

    /// An upgrade keeps its stored look: a manual dark theme stays dark, whatever gallery theme `theme_id` named.
    @Test(arguments: ["legacy", "og-clair", "og-gris", "swift", "retro-5250"])
    func anUpgradeKeepsItsStoredLook(id: String) {
        let store = InMemorySettingsStore(["auto_theme": .int(0), "theme": .int(1), "theme_id": .string(id)])
        let model = ThemeSettingsModel(store: store)
        #expect(model.autoTheme == .manual && model.manualTheme == .dark)
        #expect(model.preferredColorScheme == .dark)
    }
}
