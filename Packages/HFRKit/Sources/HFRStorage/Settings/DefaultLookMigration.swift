import HFRModels

/// #1663 (operator, 2026-12-04): a device with nothing stored opens with the « OG clair » theme (`ThemeDefinition.defaultID`),
/// where a missing `theme_id` used to read as Legacy. Run once at launch, before the first read: a store that already holds a
/// look the member (or the legacy app) set keeps Legacy, written as `theme_id` so no later default changes it; a store with none
/// takes the new default and writes nothing but the mark.
///
/// The icon needs no step here: an `icon` key that is absent reads as « H plein cadre » (`SettingKey.appIconName`), a stored one
/// keeps its raw value (`PrimaryIconSwapMigration` in the app puts a stored « Défaut » back on the Home Screen).
public enum DefaultLookMigration {
    /// The settings that carry a theme choice: the keys of Réglages › Thème and the ones the legacy app wrote for its own theme.
    static let lookKeys = [
        SettingKey.autoTheme.key, SettingKey.manualTheme.key, SettingKey.themeStyle.key, SettingKey.dayActionColor.key,
        SettingKey.nightActionColor.key, SettingKey.dayLoveColor.key, SettingKey.nightLoveColor.key,
        SettingKey.daySuperFavoriteColor.key, SettingKey.nightSuperFavoriteColor.key, SettingKey.nightBrightness.key,
        SettingKey.darkStyle.key, SettingKey.lightStyle.key
    ]
    /// The mark that the choice was made. Not a catalogue setting: it is read by this migration only, and never synced.
    static let markKey = "defaults.look.v1"

    /// Applies the rule once; returns true when something was written.
    @discardableResult
    public static func run(on store: some SettingsStore) -> Bool {
        guard store.rawValue(forKey: markKey) == nil else { return false }
        if store.rawValue(forKey: SettingKey.themeID.key) == nil,
           lookKeys.contains(where: { store.rawValue(forKey: $0) != nil }) {
            store.set(ThemeDefinition.legacyID, for: SettingKey.themeID)
        }
        store.setRawValue(.bool(true), forKey: markKey)
        return true
    }
}
