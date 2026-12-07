import HFRModels
import Testing
@testable import HFRStorage

/// #1663: a device with nothing stored gets « H plein cadre » and « OG clair »; one that already holds a look keeps it.
@Suite struct DefaultLookMigrationTests {
    @Test func aFreshStoreWritesOnlyTheMarkAndKeepsTheNewDefaults() {
        let store = InMemorySettingsStore()
        #expect(DefaultLookMigration.run(on: store))
        #expect(store.rawValue(forKey: SettingKey.themeID.key) == nil)
        #expect(store.rawValue(forKey: SettingKey.appIconName.key) == nil)
        #expect(store.value(for: SettingKey.appIconName) == "glass-h")
    }

    @Test(arguments: DefaultLookMigration.lookKeys)
    func aStoreHoldingALookKeepsLegacyAsAnExplicitChoice(key: String) {
        let store = InMemorySettingsStore([key: .string("x")])
        #expect(DefaultLookMigration.run(on: store))
        #expect(store.value(for: SettingKey.themeID) == ThemeDefinition.legacyID)
    }

    @Test func aStoredThemeIsNeverOverwritten() {
        let store = InMemorySettingsStore(["theme_id": .string("og-gris"), "auto_theme": .int(0)])
        DefaultLookMigration.run(on: store)
        #expect(store.value(for: SettingKey.themeID) == "og-gris")
    }

    @Test func aStoredIconIsNeverTouched() {
        for raw in ["superblue", "classic", "glass-h"] {
            let store = InMemorySettingsStore(["icon": .string(raw), "auto_theme": .int(3)])
            DefaultLookMigration.run(on: store)
            #expect(store.value(for: SettingKey.appIconName) == raw)
        }
    }

    @Test func itRunsOnceSoAChoiceMadeLaterOnTheNewDefaultIsNotPinnedToLegacy() {
        let store = InMemorySettingsStore()
        DefaultLookMigration.run(on: store)
        store.set(AutoThemeMode.manual, for: SettingKey.autoTheme)
        #expect(!DefaultLookMigration.run(on: store))
        #expect(store.rawValue(forKey: SettingKey.themeID.key) == nil)
    }
}
