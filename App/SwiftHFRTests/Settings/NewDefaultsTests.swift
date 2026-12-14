import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit

/// #1663 (operator, 2026-12-04): a device with nothing stored opens with « OG clair »; one with a stored or imported choice keeps it.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct NewDefaultsTests {
    // MARK: Theme

    @Test func aFreshStoreOpensOnOGClairAndWritesNothing() {
        let store = InMemorySettingsStore()
        let model = ThemeSettingsModel(store: store)
        #expect(model.theme.id == ThemeDefinition.defaultID && model.theme.id == "og-clair")
        #expect(model.themeID == nil)
        #expect(store.rawValue(forKey: "theme_id") == nil)
    }

    @Test(arguments: ["legacy", "og-gris", "swift"])
    func aStoredThemeIsKept(id: String) {
        let model = ThemeSettingsModel(store: InMemorySettingsStore(["theme_id": .string(id)]))
        #expect(model.theme.id == id)
    }

    @Test func anUpgradeThatHoldsALookKeepsLegacyThroughTheMigration() {
        let store = InMemorySettingsStore(["auto_theme": .int(0), "theme": .int(1)])
        DefaultLookMigration.run(on: store)
        #expect(ThemeSettingsModel(store: store).theme.isLegacy)
        #expect(ThemeSettingsModel(store: store).mode == .dark)
    }

    @Test func aFreshInstallThroughTheMigrationOpensOnOGClair() {
        let store = InMemorySettingsStore()
        DefaultLookMigration.run(on: store)
        #expect(ThemeSettingsModel(store: store).theme.id == "og-clair")
    }
}
