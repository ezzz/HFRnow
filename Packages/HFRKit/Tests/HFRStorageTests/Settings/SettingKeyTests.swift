import Foundation
import HFRModels
import Testing
@testable import HFRStorage

@Suite struct SettingKeyTests {
    @Test func theDarkStyleIsReadFromItsKeyAndAnUnknownValueKeepsTheDefault() {
        #expect(InMemorySettingsStore(["theme_dark_style": .int(2)]).value(for: SettingKey.darkStyle) == .oled)
        #expect(InMemorySettingsStore(["theme_dark_style": .string("1")]).value(for: SettingKey.darkStyle) == .darker)
        #expect(InMemorySettingsStore(["theme_dark_style": .int(9)]).value(for: SettingKey.darkStyle) == .standard)
    }

    /// LOT-188: the theme id is read as stored, an id no bundled theme has included (the app reads it as Legacy, the store keeps it).
    @Test func theThemeIDIsReadAsStored() {
        #expect(InMemorySettingsStore(["theme_id": .string("gone")]).value(for: SettingKey.themeID) == "gone")
        #expect(InMemorySettingsStore(["theme_id": .string("")]).value(for: SettingKey.themeID) == nil)
        let store = InMemorySettingsStore()
        store.set("swift", for: SettingKey.themeID)
        #expect(store.value(for: SettingKey.themeID) == "swift")
    }

    @Test func keysAreUniqueAndKeepTheirLegacyNames() {
        #expect(Set(SettingKey.allKeys).count == SettingKey.allKeys.count)
        // Legacy names, plus the keys added by the port (`mp_list_display`, LOT-171, `theme_id`, LOT-188, the two app-lock
        // keys, LOT-173, and `icon_previous` / `icon_revert_asked`, LOT-189, have no legacy counterpart).
        let legacy: Set = [
            "vos_sujets", "sujets_avec_cat", "favorites_auto_refresh", "compact_mode", "tabbar_minimize_on_scroll",
            "text_size_scale", "haptics", "landscape_mode", "icon", "auto_theme", "theme", "theme_style",
            "theme_day_color_action", "theme_night_color_action", "theme_day_color_love", "theme_night_color_love",
            "theme_day_color_superfavori", "theme_night_color_superfavori", "theme_night_brightness",
            "blacklist_hide_pseudo", "filter_posts_quotes", "filter_posts_min_quotes", "size_smileys",
            "embedded_videos", "display_sig", "display_images", "mpstorage_active", "mpstorage_last_rw",
            "mp_badge_enabled", "recherche_categorie", "rehost_use_link", "rehost_resize_before_upload",
            "HFRswiftStartupScreen", "open_links_in_default_browser", "text_size_percent",
            "topic_page_swipe_navigation", "FavoritesShowCollapsedSections", "mp_list_display", "reply_button_behavior",
            "theme_dark_style", "theme_light_style", "theme_id", "app_lock_enabled", "app_lock_grace_seconds",
            "HFRswiftGlobalTopicListFlag",
            "icon_previous", "icon_revert_asked",
            // LOT-166: the two seasonal toggles, new.
            "season.automatic", "season.animations", "season.fir", "season.noel.activeYear", "season.samain.activeYear",
            // #903: the Réglages › Expérimental switches, new.
            "experimental.modernComposer", "experimental.searchTab", "experimental.mpDarkTopic",
            "experimental.denseRows", "experimental.imageLoadingChoice",
            // #1003: the first activation of « Chargement des images », new.
            "experimental.imageLoadingChoice.started", "experimental.pageBubble", "experimental.uploaderV2",
            // LOT-140: the background MP check interval, new.
            "mp_check_interval",
            // #1060: the « Notifications » switch of Réglages › Notifications MP, new.
            "mp_notifications_enabled",
            // #1058: the Favoris « Non lus / Tous » button, new.
            "favorites_unread_only",
            // LOT-133: the Alertes Qualitay last check (legacy name, new encoding).
            "last_check_aq"
        ]
        #expect(Set(SettingKey.allKeys) == legacy)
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
        #expect(store.value(for: SettingKey.appIconPrevious) == nil)
        #expect(store.value(for: SettingKey.appIconRevertAsked) == nil)
        #expect(store.value(for: SettingKey.privateMessageBadge))
        // #1060: absent for every member who ran an earlier version, so notifications stay on.
        #expect(store.value(for: SettingKey.mpNotificationsEnabled))
        #expect(store.value(for: SettingKey.autoTheme) == .system)
        #expect(store.value(for: SettingKey.manualTheme) == .light)
        #expect(store.value(for: SettingKey.themeStyle) == .modern)
        #expect(store.value(for: SettingKey.topicPageSwipe))
        #expect(store.value(for: SettingKey.dayActionColor) == nil)
        #expect(store.value(for: SettingKey.nightBrightness) == nil)
        #expect(store.value(for: SettingKey.darkStyle) == .standard)
        #expect(store.value(for: SettingKey.themeID) == nil)
        #expect(!store.value(for: SettingKey.hideBlocklistedPosts))
        #expect(store.value(for: SettingKey.quoteFilterExceptions) == .standard)
        #expect(store.value(for: SettingKey.quoteFilterMinimumCount) == 3)
        #expect(store.value(for: SettingKey.doubleSizeSmileys))
        #expect(store.value(for: SettingKey.embeddedVideos) == .inlinePlayer)
        #expect(!store.value(for: SettingKey.displaySignatures))
        #expect(store.value(for: SettingKey.displayImages) == .always)
        #expect(!store.value(for: SettingKey.mpStorageActive))
        #expect(store.value(for: SettingKey.mpStorageLastSync) == nil)
        #expect(store.value(for: SettingKey.searchCategory) == .forum(13))
        #expect(store.value(for: SettingKey.rehostLinkMode) == .imageWithLink)
        #expect(store.value(for: SettingKey.rehostMaxDimension) == .px1200)
        #expect(store.value(for: SettingKey.seasonalThemesAutomatic))
        #expect(store.value(for: SettingKey.seasonalAnimations))
        #expect(store.value(for: SettingKey.seasonalFir))
        #expect(store.value(for: SettingKey.noelActiveYear) == nil)
        // #903: every experimental switch is off; the modern composer too since #855 delivered legacy's.
        #expect(!store.value(for: SettingKey.experimentalModernComposer))
        #expect(!store.value(for: SettingKey.experimentalSearchTab))
        #expect(!store.value(for: SettingKey.experimentalMPDarkTopic))
        #expect(!store.value(for: SettingKey.experimentalDenseRows))
        #expect(!store.value(for: SettingKey.experimentalImageLoadingChoice))
        #expect(!store.value(for: SettingKey.experimentalImageLoadingChoiceStarted), "#1003: no activation yet")
        #expect(!store.value(for: SettingKey.experimentalPageBubble), "#1690: the page bubble is off by default")
        #expect(!store.value(for: SettingKey.experimentalUploaderV2), "#1754: the default uploader stays")
    }

    /// LOT-166: one set of Noël keys per season, named after its year (THEMES.md §5), all empty at first.
    @Test func theNoelKeysOfASeasonAreNamedAfterItsYear() {
        #expect(SettingKey.noelArrivalShown(year: 2026).key == noelKey(2026, "arrivalShown"))
        #expect(SettingKey.noelOptedOut(year: 2026).key == noelKey(2026, "optedOut"))
        #expect(SettingKey.noelArrivalPending(year: 2026).key == noelKey(2026, "arrivalPending"))
        #expect(SettingKey.noelPreviousThemeID(year: 2026).key == noelKey(2026, "previousThemeID"))
        #expect(SettingKey.noelPackingShown(year: 2027).key == noelKey(2027, "packingShown"))
        #expect(SettingKey.noelThemeID(year: 2026).key == noelKey(2026, "themeID"))
        let store = InMemorySettingsStore()
        #expect(!store.value(for: SettingKey.noelArrivalShown(year: 2026)))
        #expect(!store.value(for: SettingKey.noelOptedOut(year: 2026)))
        #expect(store.value(for: SettingKey.noelPreviousThemeID(year: 2026)) == nil)
        #expect(!store.value(for: SettingKey.noelPackingShown(year: 2026)))
        #expect(store.value(for: SettingKey.noelThemeID(year: 2026)) == nil)
        store.set("legacy", for: SettingKey.noelPreviousThemeID(year: 2026))
        #expect(store.value(for: SettingKey.noelPreviousThemeID(year: 2026)) == "legacy")
        #expect(store.value(for: SettingKey.noelPreviousThemeID(year: 2027)) == nil)
        #expect(!store.value(for: SettingKey.noelArrivalPending(year: 2026)))
        store.set(2026, for: SettingKey.noelActiveYear)
        #expect(store.rawValue(forKey: "season.noel.activeYear") == .int(2026))
        store.set(nil, for: SettingKey.noelActiveYear)
        #expect(store.rawValue(forKey: "season.noel.activeYear") == nil)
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
            "display_sig": .string("yes"), "size_smileys": .string("default"), "embedded_videos": .string("both"),
            "display_images": .string("wifi")
        ])
        #expect(store.value(for: SettingKey.displaySignatures))
        #expect(!store.value(for: SettingKey.doubleSizeSmileys))
        #expect(store.value(for: SettingKey.embeddedVideos) == .playerAndLink)
        #expect(store.value(for: SettingKey.displayImages) == .wifiOnly)
        store.set(false, for: SettingKey.displaySignatures)
        store.set(true, for: SettingKey.doubleSizeSmileys)
        #expect(store.rawValue(forKey: "display_sig") == .string("no"))
        #expect(store.rawValue(forKey: "size_smileys") == .string("double"))
    }

    @Test func unknownEnumStringFallsBackToTheDefault() {
        let store = InMemorySettingsStore(["embedded_videos": .string("sometimes"), "display_images": .int(4)])
        #expect(store.value(for: SettingKey.embeddedVideos) == .inlinePlayer)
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

/// A Noël season key built from its parts, as THEMES.md §5 names it: `season.noel.<year>.<name>`.
private func noelKey(_ year: Int, _ name: String) -> String {
    ["season", "noel", String(year), name].joined(separator: ".")
}

@Suite struct LightStyleSettingTests {
    /// #1213: `theme_light_style` is « Blanc » (0) when absent, and an unknown or unreadable value keeps that default (tolerant
    /// decoding: a version that knows more styles may have written it).
    @Test func theLightStyleIsReadFromItsKeyAndAnythingUnknownKeepsBlanc() {
        #expect(InMemorySettingsStore().value(for: SettingKey.lightStyle) == .blanc)
        #expect(InMemorySettingsStore(["theme_light_style": .int(1)]).value(for: SettingKey.lightStyle) == .doux)
        #expect(InMemorySettingsStore(["theme_light_style": .string("1")]).value(for: SettingKey.lightStyle) == .doux)
        #expect(InMemorySettingsStore(["theme_light_style": .int(7)]).value(for: SettingKey.lightStyle) == .blanc)
        #expect(InMemorySettingsStore(["theme_light_style": .string("soft")]).value(for: SettingKey.lightStyle) == .blanc)
        let store = InMemorySettingsStore()
        store.set(LightStyle.doux, for: SettingKey.lightStyle)
        #expect(store.value(for: SettingKey.lightStyle) == .doux)
    }
}
