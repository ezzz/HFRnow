import Testing
@testable import HFRStorage

/// `Setting.scope` against the ADR 0013 matrix (appendix E), key by key (LOT-172).
@Suite struct SettingScopeTests {
    /// The matrix, for every key of the catalogue.
    static let matrix: [String: SettingScope] = [
        "vos_sujets": .synced, "sujets_avec_cat": .synced, "favorites_auto_refresh": .synced,
        "HFRswiftStartupScreen": .synced, "open_links_in_default_browser": .synced,
        "topic_page_swipe_navigation": .synced, "mp_list_display": .synced, "reply_button_behavior": .synced,
        "auto_theme": .synced, "theme": .synced, "theme_style": .synced,
        "theme_day_color_action": .synced, "theme_night_color_action": .synced,
        "theme_day_color_love": .synced, "theme_night_color_love": .synced,
        "theme_day_color_superfavori": .synced, "theme_night_color_superfavori": .synced,
        "theme_night_brightness": .synced,
        "blacklist_hide_pseudo": .synced, "filter_posts_quotes": .synced, "filter_posts_min_quotes": .synced,
        "display_sig": .synced, "embedded_videos": .synced, "rehost_use_link": .synced, "rehost_resize_before_upload": .synced,
        "compact_mode": .device, "tabbar_minimize_on_scroll": .device, "text_size_scale": .device,
        "text_size_percent": .device, "haptics": .device, "landscape_mode": .device, "icon": .device,
        "theme_dark_style": .device, "theme_light_style": .device, "theme_id": .device, "mp_badge_enabled": .device,
        "display_images": .device,
        "recherche_categorie": .device,
        "FavoritesShowCollapsedSections": .device, "favorites_unread_only": .device, "HFRswiftGlobalTopicListFlag": .device,
        // Dropped or replaced: never synced. `size_smileys` has no reader (LOT-119), `mpstorage_active` becomes the
        // per-account record of §7, `mpstorage_last_rw` is this device's last sync. (`embedded_videos` syncs since
        // #1148, ADR 0013 Amendment 6.)
        "size_smileys": .device, "mpstorage_active": .device, "mpstorage_last_rw": .device,
        // LOT-173: the app lock is a property of the device (ADR 0013 §6, appendix E's device-capability rule).
        "app_lock_enabled": .device, "app_lock_grace_seconds": .device,
        // LOT-189: the dated-icon bookkeeping follows the icon the device shows.
        "icon_previous": .device, "icon_revert_asked": .device,
        // LOT-166: seasonal themes are a presentation of this device, like the dark style (THEMES.md §5).
        "season.automatic": .device, "season.animations": .device, "season.fir": .device, "season.noel.activeYear": .device,
        "season.samain.activeYear": .device,
        // #903: the Expérimental switches try a presentation on this device.
        "experimental.modernComposer": .device, "experimental.searchTab": .device, "experimental.mpDarkTopic": .device,
        "experimental.denseRows": .device, "experimental.imageLoadingChoice": .device,
        // #1003: the first activation of « Chargement des images » happened on this device.
        "experimental.imageLoadingChoice.started": .device, "experimental.pageBubble": .device,
        // #1754: « Uploader img3 v2 ».
        "experimental.uploaderV2": .device,
        // LOT-140: the background check runs on this device.
        "mp_check_interval": .device,
        // #1060: notifications follow this device's iOS permission, like the badge.
        "mp_notifications_enabled": .device,
        // LOT-133: the last time this device showed the Alertes Qualitay list (ADR 0013 appendix E: "AQ counter and last check", No).
        "last_check_aq": .device
    ]

    @Test func everyCatalogueKeyHasTheMatrixScope() {
        #expect(Set(SettingKey.allKeys) == Set(Self.matrix.keys))
        for setting in SettingKey.all {
            #expect(setting.scope == Self.matrix[setting.key], "\(setting.key)")
        }
        #expect(SettingKey.syncedKeys == Set(Self.matrix.filter { $0.value == .synced }.keys))
    }

    /// LOT-166: the per-season Noël keys are outside the static catalogue (one set per year) and never sync (THEMES.md §5).
    @Test func theNoelSeasonKeysStayOnTheDevice() {
        let keys = SettingKey.noelSeason(year: 2026)
        #expect(keys.map(\.key) == [
            "season.noel.2026.arrivalShown", "season.noel.2026.arrivalPending", "season.noel.2026.optedOut",
            "season.noel.2026.previousThemeID", "season.noel.2026.packingShown", "season.noel.2026.themeID"
        ])
        #expect(keys.allSatisfy { $0.scope == .device })
        #expect(SettingKey.syncedKeys.isDisjoint(with: keys.map(\.key)))
    }

    /// LOT-191: the Samain keys follow the same rule, and name the season by the year of its October.
    @Test func theSamainSeasonKeysStayOnTheDevice() {
        let keys = SettingKey.samainSeason(year: 2027)
        #expect(keys.map(\.key) == [
            "season.samain.2027.arrivalShown", "season.samain.2027.arrivalPending", "season.samain.2027.optedOut",
            "season.samain.2027.previousThemeID", "season.samain.2027.packingShown", "season.samain.2027.themeID"
        ])
        #expect(keys.allSatisfy { $0.scope == .device })
        #expect(SettingKey.syncedKeys.isDisjoint(with: keys.map(\.key)))
        #expect(SettingKey.samainActiveYear.key == "season.samain.activeYear")
    }

    /// LOT-194: the 14 July overlay's per-year key never syncs (each device plays it once).
    @Test func theFeteNationaleKeyStaysOnTheDevice() {
        let key = SettingKey.feteNationaleShown(year: 2027)
        #expect(key.key == "event.fete-nationale.2027")
        #expect(key.scope == .device)
        #expect(!SettingKey.syncedKeys.contains(key.key))
    }

    /// #1842: the one-time return to Legacy is done once per device.
    @Test func theLegacyRestoreKeyStaysOnTheDevice() {
        let key = SettingKey.seasonLegacyRestored
        #expect(key.key == "season.legacyRestored")
        #expect(key.scope == .device)
        #expect(!SettingKey.syncedKeys.contains(key.key))
    }

    /// #1842: whether a seasonal theme was switched on automatically stays on the device.
    @Test func theAutoSwitchedKeysStayOnTheDevice() {
        for (family, year) in [("noel", 2026), ("samain", 2027)] {
            let key = SettingKey.seasonAutoSwitched(family: family, year: year)
            #expect(key.key == "season.\(family).\(year).autoSwitched")
            #expect(key.scope == .device)
            #expect(!SettingKey.syncedKeys.contains(key.key))
        }
    }

    @Test func theSevenThemeKeysSyncUnchanged() {
        let theme = [
            "theme_day_color_action", "theme_night_color_action", "theme_day_color_love", "theme_night_color_love",
            "theme_day_color_superfavori", "theme_night_color_superfavori", "theme_night_brightness"
        ]
        #expect(Set(theme).isSubset(of: SettingKey.syncedKeys))
    }

    /// ADR 0013 §1 rule 2: no cookie, token or draft ever enters iCloud KVS.
    @Test func noSyncedKeyHoldsASecretOrADraft() {
        let forbidden = ["md_user", "md_passs", "md_id", "md_data", "hash_check", "composerDraftText", "brouillon"]
        #expect(SettingKey.syncedKeys.isDisjoint(with: forbidden))
        for key in SettingKey.syncedKeys {
            let lowered = key.lowercased()
            #expect(!["cookie", "token", "hash", "draft", "password", "md_"].contains { lowered.contains($0) }, "\(key)")
        }
    }

    @Test func syncedKeepsTheCodecAndTheDefault() {
        let setting = Setting.bool("example", default: true)
        #expect(setting.scope == .device)
        let synced = setting.synced
        #expect(synced.scope == .synced)
        #expect(synced.key == "example")
        #expect(synced.value(from: nil))
        #expect(synced.rawValue(for: false) == .bool(false))
    }
}
