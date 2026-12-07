import HFRStorage

extension InMemorySettingsStore {
    /// A store that holds the Legacy theme as a chosen one, with `values` on top: what an upgrade carries (`DefaultLookMigration`,
    /// #1663), for the tests of the Legacy look. An empty store opens on « OG clair ».
    static func holdingLegacyTheme(_ values: [String: SettingRawValue] = [:]) -> InMemorySettingsStore {
        InMemorySettingsStore(values.merging(["theme_id": .string("legacy")]) { stored, _ in stored })
    }
}
