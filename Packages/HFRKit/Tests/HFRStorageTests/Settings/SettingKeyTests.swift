import Foundation
import HFRModels
import Testing
@testable import HFRStorage

@Suite struct SettingKeyTests {
    @Test func keysAreUniqueAndKeepTheirLegacyNames() {
        #expect(Set(SettingKey.allKeys).count == SettingKey.allKeys.count)
        // Legacy names; the keys added by the port are marked.
        let legacy: Set = [
            "vos_sujets", "sujets_avec_cat", "favorites_auto_refresh", "compact_mode", "tabbar_minimize_on_scroll",
            "text_size_scale", "haptics", "landscape_mode", "icon", "auto_theme", "theme", "theme_style",
            "theme_day_color_action", "theme_night_color_action", "theme_day_color_love", "theme_night_color_love",
            "theme_day_color_superfavori", "theme_night_color_superfavori", "theme_night_brightness",
            "blacklist_hide_pseudo", "filter_posts_quotes", "filter_posts_min_quotes", "size_smileys",
            "display_sig", "display_images", "mpstorage_active", "mpstorage_last_rw",
            "mp_badge_enabled", "recherche_categorie", "rehost_use_link", "rehost_resize_before_upload",
            "HFRswiftStartupScreen", "open_links_in_default_browser",
            "topic_page_swipe_navigation", "FavoritesShowCollapsedSections", "reply_button_behavior",
            "HFRswiftGlobalTopicListFlag",
            // #1058: the Favoris « Non lus / Tous » button, new.
            "favorites_unread_only",
            // LOT-133: the Alertes Qualitay last check (legacy name, new encoding).
            "last_check_aq"
        ]
        #expect(Set(SettingKey.allKeys) == legacy)
    }

    /// #1937: the Messages switch's keys (`mp_list_display`, `mp_list_segment.<account>`) left the catalogue; a value an earlier
    /// build stored is never read, and every setting still reads its default.
    @Test func theRemovedMessagesSwitchKeysAreIgnored() {
        #expect(!SettingKey.allKeys.contains("mp_list_display"))
        #expect(!SettingKey.allKeys.contains { $0.hasPrefix("mp_list_segment") })
        let store = InMemorySettingsStore(["mp_list_display": .string("split"), "mp_list_segment.alice": .string("group")])
        #expect(store.value(for: SettingKey.favoritesSource) == .flagsAndFavorites)
        #expect(store.value(for: SettingKey.replyButtonBehavior) == .quick)
    }

    @Test func emptyStoreYieldsEveryDefault() {
        let store = InMemorySettingsStore()
        #expect(store.value(for: SettingKey.favoritesSource) == .flagsAndFavorites)
        #expect(store.value(for: SettingKey.favoritesGroupedByCategory))
        #expect(!store.value(for: SettingKey.favoritesAutoRefresh))
        #expect(!store.value(for: SettingKey.favoritesShowsCollapsedSections))
        #expect(!store.value(for: SettingKey.favoritesUnreadOnly))
        #expect(!store.value(for: SettingKey.compactMode))
        #expect(store.value(for: SettingKey.tabBarMinimizesOnScroll))
        #expect(store.value(for: SettingKey.textSizeScale) == .percent100)
        #expect(store.value(for: SettingKey.haptics))
        #expect(store.value(for: SettingKey.landscapeMode) == .galerieMessage)
        #expect(store.value(for: SettingKey.appIconName) == "superblue")
        #expect(store.value(for: SettingKey.privateMessageBadge))
        #expect(store.value(for: SettingKey.autoTheme) == .system)
        #expect(store.value(for: SettingKey.manualTheme) == .light)
        #expect(store.value(for: SettingKey.themeStyle) == .modern)
        #expect(store.value(for: SettingKey.topicPageSwipe))
        #expect(store.value(for: SettingKey.dayActionColor) == nil)
        #expect(store.value(for: SettingKey.nightBrightness) == nil)
        #expect(!store.value(for: SettingKey.hideBlocklistedPosts))
        #expect(store.value(for: SettingKey.quoteFilterExceptions) == .standard)
        #expect(store.value(for: SettingKey.quoteFilterMinimumCount) == 3)
        #expect(store.value(for: SettingKey.doubleSizeSmileys))
        #expect(!store.value(for: SettingKey.displaySignatures))
        #expect(store.value(for: SettingKey.displayImages) == .always)
        #expect(!store.value(for: SettingKey.mpStorageActive))
        #expect(store.value(for: SettingKey.mpStorageLastSync) == nil)
        #expect(store.value(for: SettingKey.searchCategory) == .forum(13))
        #expect(store.value(for: SettingKey.rehostLinkMode) == .imageWithLink)
        #expect(store.value(for: SettingKey.rehostMaxDimension) == .px1200)
    }

    /// #1899: the seasonal themes are gone, and so are their keys. A store an earlier build wrote still holds them: nothing reads
    /// them, the catalogue lists none, and the store keeps answering for the settings that remain.
    @Test func theRemovedSeasonalKeysAreIgnored() {
        let store = InMemorySettingsStore()
        store.setRawValue(.bool(false), forKey: "season.automatic")
        store.setRawValue(.int(2026), forKey: "season.noel.activeYear")
        store.setRawValue(.string("swift"), forKey: "season.noel.2026.previousThemeID")
        store.setRawValue(.bool(true), forKey: "event.fete-nationale.2026")
        #expect(!SettingKey.allKeys.contains { $0.hasPrefix("season.") || $0.hasPrefix("event.") })
        #expect(store.value(for: SettingKey.autoTheme) == .system)
    }

    /// #1898: Réglages › Expérimental is gone, and so are its keys. A store an earlier build wrote still holds them: nothing reads
    /// them, the catalogue lists none, the launch clean-up leaves them alone, and the store keeps answering for the settings that
    /// remain (`display_images` included, which the image-loading option used to write).
    @Test func theRemovedExperimentalKeysAreIgnored() {
        let removed = [
            "experimental.modernComposer", "experimental.searchTab", "experimental.mpDarkTopic", "experimental.denseRows",
            "experimental.imageLoadingChoice", "experimental.imageLoadingChoice.started", "experimental.pageBubble",
            "experimental.uploaderV2", "experimental.mpStorageSwitches"
        ]
        let store = InMemorySettingsStore()
        for key in removed { store.setRawValue(.bool(true), forKey: key) }
        store.setRawValue(.string("no"), forKey: "display_images")
        #expect(!SettingKey.allKeys.contains { $0.hasPrefix("experimental.") })
        LegacySettingsNormalizer.run(on: store)
        #expect(store.value(for: SettingKey.displayImages) == .never)
        #expect(store.value(for: SettingKey.autoTheme) == .system)
        #expect(store.value(for: SettingKey.haptics))
    }

    /// #1903: Réglages holds legacy's settings only (`AppSettingsView.swift:374-596` @ 87fe0d1c). A store an earlier build wrote
    /// still holds the keys of the settings legacy lacks (« Vidéos », the slider's text size, the MP check interval and
    /// « Notifications », the app lock): the catalogue lists none of them, nothing syncs them, and the settings that remain read as
    /// before, but for the text size: the normalizer maps the slider's percent onto `text_size_scale` (85 % is Standard, #1921).
    @Test func theRemovedSettingsKeysAreIgnored() {
        let removed: [String: SettingRawValue] = [
            "embedded_videos": .string("no"), "text_size_percent": .int(85), "mp_check_interval": .int(0),
            "mp_notifications_enabled": .bool(false), "app_lock_enabled": .bool(true), "app_lock_grace_seconds": .int(300)
        ]
        let store = InMemorySettingsStore(removed.merging(["text_size_scale": .int(110), "mp_badge_enabled": .bool(false)]) { $1 })
        for key in removed.keys {
            #expect(!SettingKey.allKeys.contains(key), "\(key) is no longer a setting")
            #expect(!SettingKey.syncedKeys.contains(key))
        }
        LegacySettingsNormalizer.run(on: store)
        #expect(store.value(for: SettingKey.textSizeScale) == .percent100)
        #expect(store.rawValue(forKey: "text_size_percent") == nil)
        #expect(!store.value(for: SettingKey.privateMessageBadge))
        #expect(!store.value(for: SettingKey.displaySignatures))
    }

    /// #1900: one rendering, Legacy's (`AppSettingsView.swift:421-466` @ 87fe0d1c has no gallery and no light or dark style). A
    /// store an earlier build wrote still holds `theme_id`, `theme_dark_style` and `theme_light_style`: the catalogue lists none of
    /// them and the theme settings that remain read as before.
    @Test func theRemovedThemeKeysAreIgnored() {
        let store = InMemorySettingsStore([
            "theme_id": .string("og-clair"), "theme_dark_style": .int(2), "theme_light_style": .int(1), "defaults.look.v1": .bool(true),
            "auto_theme": .int(0), "theme": .int(1), "theme_night_brightness": .double(0.5)
        ])
        for key in ["theme_id", "theme_dark_style", "theme_light_style", "defaults.look.v1"] {
            #expect(!SettingKey.allKeys.contains(key), "\(key) is no longer a setting")
            #expect(!SettingKey.syncedKeys.contains(key))
        }
        #expect(store.value(for: SettingKey.autoTheme) == .manual)
        #expect(store.value(for: SettingKey.manualTheme) == .dark)
        #expect(store.value(for: SettingKey.nightBrightness) == 0.5)
    }

    @Test(arguments: [
        (SettingRawValue.bool(false), false), (.bool(true), true), (.int(0), false), (.int(1), true), (.int(5), true),
        (.string("1"), true), (.string("0"), false), (.string(" YES "), true), (.string("off"), false),
        (.string("On"), true), (.string("false"), false), (.double(0), false)
    ])
    func hapticsReadsEveryLegacyShape(raw: SettingRawValue, expected: Bool) {
        let store = InMemorySettingsStore([SettingKey.haptics.key: raw])
        #expect(store.value(for: SettingKey.haptics) == expected)
    }

    @Test func unparsableBooleanFallsBackToTheDefault() {
        let store = InMemorySettingsStore([SettingKey.haptics.key: .string("maybe")])
        #expect(store.value(for: SettingKey.haptics))
        let off = InMemorySettingsStore([SettingKey.compactMode.key: .string("maybe")])
        #expect(!off.value(for: SettingKey.compactMode))
    }

    @Test(arguments: [
        (SettingRawValue.string("0"), FavoritesSource.flagsAndFavorites), (.string("1"), .favoritesOnly),
        (.int(1), .favoritesOnly), (.int(0), .flagsAndFavorites), (.bool(true), .favoritesOnly),
        (.string("2"), .flagsAndFavorites), (.string("x"), .flagsAndFavorites), (.double(1.0), .favoritesOnly)
    ])
    func favoritesSourceCoercesStringAndInteger(raw: SettingRawValue, expected: FavoritesSource) {
        let store = InMemorySettingsStore([SettingKey.favoritesSource.key: raw])
        #expect(store.value(for: SettingKey.favoritesSource) == expected)
    }

    @Test func favoritesSourceIsWrittenAsTheLegacyString() {
        let store = InMemorySettingsStore()
        store.set(.favoritesOnly, for: SettingKey.favoritesSource)
        #expect(store.rawValue(forKey: "vos_sujets") == .string("1"))
    }

    @Test(arguments: [
        (SettingRawValue.int(0), AutoThemeMode.manual), (.int(3), .system), (.int(1), .system), (.int(2), .system),
        (.int(-4), .system), (.string("0"), .manual), (.string("junk"), .system)
    ])
    func autoThemeClampsUnknownValuesToSystem(raw: SettingRawValue, expected: AutoThemeMode) {
        let store = InMemorySettingsStore([SettingKey.autoTheme.key: raw])
        #expect(store.value(for: SettingKey.autoTheme) == expected)
    }

    @Test(arguments: [
        (SettingRawValue.int(1), ThemeVariant.dark), (.int(0), .light), (.int(7), .light), (.string("1"), .dark)
    ])
    func manualThemeIsDarkOnlyForOne(raw: SettingRawValue, expected: ThemeVariant) {
        let store = InMemorySettingsStore([SettingKey.manualTheme.key: raw])
        #expect(store.value(for: SettingKey.manualTheme) == expected)
    }

    @Test(arguments: [
        (SettingRawValue.string("none"), LandscapeMode.none), (.string("galerie_message"), .galerieMessage),
        (.string("whatever"), .galerieMessage), (.int(1), .galerieMessage)
    ])
    func landscapeModeIsOffOnlyForNone(raw: SettingRawValue, expected: LandscapeMode) {
        let store = InMemorySettingsStore([SettingKey.landscapeMode.key: raw])
        #expect(store.value(for: SettingKey.landscapeMode) == expected)
    }

    @Test(arguments: [
        (SettingRawValue.string("wl_pseudo"), QuoteFilterExceptions.standard), (.string("pseudo"), .mentionsOwnPseudo),
        (.string("wl"), .allowlistedAuthors), (.string(""), QuoteFilterExceptions()), (.string("other"), QuoteFilterExceptions())
    ])
    func quoteFilterUsesTheLegacySubstringRules(raw: SettingRawValue, expected: QuoteFilterExceptions) {
        let store = InMemorySettingsStore([SettingKey.quoteFilterExceptions.key: raw])
        #expect(store.value(for: SettingKey.quoteFilterExceptions) == expected)
    }

    @Test(arguments: [QuoteFilterExceptions.standard, .mentionsOwnPseudo, .allowlistedAuthors, QuoteFilterExceptions()])
    func quoteFilterRoundTrips(value: QuoteFilterExceptions) {
        let store = InMemorySettingsStore()
        store.set(value, for: SettingKey.quoteFilterExceptions)
        #expect(store.value(for: SettingKey.quoteFilterExceptions) == value)
    }

    @Test(arguments: [(0, 3), (-2, 3), (4, 4), (10, 10)])
    func minimumQuoteCountBelowOneReadsAsThree(stored: Int, expected: Int) {
        let store = InMemorySettingsStore([SettingKey.quoteFilterMinimumCount.key: .int(stored)])
        #expect(store.value(for: SettingKey.quoteFilterMinimumCount) == expected)
    }

    @Test func stringlyTypedFlagsFollowTheirLegacyEquality() {
        let store = InMemorySettingsStore([
            "display_sig": .string("yes"), "size_smileys": .string("default"), "display_images": .string("wifi")
        ])
        #expect(store.value(for: SettingKey.displaySignatures))
        #expect(!store.value(for: SettingKey.doubleSizeSmileys))
        #expect(store.value(for: SettingKey.displayImages) == .wifiOnly)
        store.set(false, for: SettingKey.displaySignatures)
        store.set(true, for: SettingKey.doubleSizeSmileys)
        #expect(store.rawValue(forKey: "display_sig") == .string("no"))
        #expect(store.rawValue(forKey: "size_smileys") == .string("double"))
    }

    @Test func unknownEnumStringFallsBackToTheDefault() {
        let store = InMemorySettingsStore(["reply_button_behavior": .string("sometimes"), "display_images": .int(4)])
        #expect(store.value(for: SettingKey.replyButtonBehavior) == .quick)
        #expect(store.value(for: SettingKey.displayImages) == .always)
    }

    @Test func searchCategoryAcceptsNumbersAndRejectsGarbage() {
        let store = InMemorySettingsStore(["recherche_categorie": .int(25)])
        #expect(store.value(for: SettingKey.searchCategory) == .forum(25))
        store.setRawValue(.string("prive"), forKey: "recherche_categorie")
        #expect(store.value(for: SettingKey.searchCategory) == .privateMessages)
        store.setRawValue(.string("-1"), forKey: "recherche_categorie")
        #expect(store.value(for: SettingKey.searchCategory) == .forum(13))
    }

    @Test func integerEnumsRejectValuesWithoutACase() {
        let store = InMemorySettingsStore([
            "text_size_scale": .int(115), "rehost_resize_before_upload": .int(500), "theme_style": .int(9),
            "rehost_use_link": .string("2")
        ])
        #expect(store.value(for: SettingKey.textSizeScale) == .percent100)
        #expect(store.value(for: SettingKey.rehostMaxDimension) == .px1200)
        #expect(store.value(for: SettingKey.themeStyle) == .modern)
        #expect(store.value(for: SettingKey.rehostLinkMode) == .linkOnly)
    }

    @Test func settingRoundTripsThroughTheStoreAndResetRestoresTheDefault() {
        let store = InMemorySettingsStore()
        store.set(.percent130, for: SettingKey.textSizeScale)
        #expect(store.value(for: SettingKey.textSizeScale) == .percent130)
        store.reset(SettingKey.textSizeScale)
        #expect(store.rawValue(forKey: "text_size_scale") == nil)
        #expect(store.value(for: SettingKey.textSizeScale) == .percent100)
    }

    @Test func settingNilOptionalRemovesTheKey() {
        let store = InMemorySettingsStore()
        store.set(ThemeColor(red: 1, green: 0, blue: 0.5), for: SettingKey.dayActionColor)
        #expect(store.rawValue(forKey: "theme_day_color_action") == .string("{1.000, 0.000, 0.500, 1.000}"))
        store.set(nil, for: SettingKey.dayActionColor)
        #expect(store.rawValue(forKey: "theme_day_color_action") == nil)
    }

    @Test func lastSyncDateRoundTripsAndDashMeansNever() {
        let store = InMemorySettingsStore(["mpstorage_last_rw": .string("-")])
        #expect(store.value(for: SettingKey.mpStorageLastSync) == nil)
        let date = Date(timeIntervalSince1970: 1_761_000_000)
        store.set(date, for: SettingKey.mpStorageLastSync)
        #expect(store.value(for: SettingKey.mpStorageLastSync) == date)
        let text = store.rawValue(forKey: "mpstorage_last_rw")
        guard case .string(let value)? = text else {
            Issue.record("expected a string")
            return
        }
        #expect(value.count == 19)
        #expect(value.dropFirst(2).first == "-")
    }
}

@Suite struct TopicListFlagSettingTests {
    @Test func theLastChoiceIsReadFromTheLegacyKeyAndDefaultsToAll() {
        #expect(SettingKey.topicListFlag.key == "HFRswiftGlobalTopicListFlag")
        #expect(InMemorySettingsStore().value(for: SettingKey.topicListFlag) == .all)
        #expect(InMemorySettingsStore([SettingKey.topicListFlag.key: .int(1)]).value(for: SettingKey.topicListFlag) == .favorites)
        #expect(InMemorySettingsStore([SettingKey.topicListFlag.key: .int(2)]).value(for: SettingKey.topicListFlag) == .tracked)
        #expect(InMemorySettingsStore([SettingKey.topicListFlag.key: .int(3)]).value(for: SettingKey.topicListFlag) == .read)
        // `@AppStorage` wrote an Int; an unknown or foreign value is "Tous", like legacy's `?? .all`.
        #expect(InMemorySettingsStore([SettingKey.topicListFlag.key: .int(9)]).value(for: SettingKey.topicListFlag) == .all)
        #expect(InMemorySettingsStore([SettingKey.topicListFlag.key: .string("x")]).value(for: SettingKey.topicListFlag) == .all)
    }

    @Test func eachChoiceAsksHFRForItsOwnTopicFilter() {
        // Legacy `fetchContentForForum:flagIndex:` (`ObjCForumTopicsLoaderWorker.m`): Favoris owntopic 3, Suivis 1, Lus 2.
        #expect(TopicListFlag.all.filter == .all)
        #expect(TopicListFlag.favorites.filter == .favorites)
        #expect(TopicListFlag.tracked.filter == .flagged)
        #expect(TopicListFlag.read.filter == .read)
        #expect(TopicListFilter.favorites.rawValue == 3 && TopicListFilter.flagged.rawValue == 1 && TopicListFilter.read.rawValue == 2)
    }

    @Test func aChoiceIsWrittenAsItsLegacyInteger() {
        let store = InMemorySettingsStore()
        store.set(.read, for: SettingKey.topicListFlag)
        #expect(store.rawValue(forKey: "HFRswiftGlobalTopicListFlag") == .int(3))
    }
}
