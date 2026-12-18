// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

/// The catalogue of user preferences. Every key keeps its legacy `UserDefaults` name (audit E §3.1) so an update
/// from the old app finds the user's choices untouched; SwiftUI `@AppStorage` can reuse `key` and `defaultValue`.
///
/// Out of scope: counters and UI state living in defaults (`nb_mp`, `SuperFavoritesIds`, ... E §3.2), owned by their stores.
public enum SettingKey {
    // MARK: Favorites

    /// `vos_sujets`: which list the Favorites tab shows.
    public static let favoritesSource = Setting<FavoritesSource>(
        key: "vos_sujets",
        defaultValue: .flagsAndFavorites,
        decode: { SettingCoercion.int($0).map(FavoritesSource.legacyDecode) },
        // The legacy seed and `@AppStorage` hold a string; `integerForKey:` coerces it.
        encode: { .string(String($0.rawValue)) }
    ).synced
    /// `sujets_avec_cat`: group favorites by category.
    public static let favoritesGroupedByCategory = Setting.bool("sujets_avec_cat", default: true).synced
    /// `favorites_auto_refresh`.
    public static let favoritesAutoRefresh = Setting.bool("favorites_auto_refresh", default: false).synced
    /// `FavoritesShowCollapsedSections` (`Favorites.swift` @ 2440d79, `FavoritesListView`): show the collapsed sections, and the empty ones
    /// in the "flags and favorites" mode. Legacy never registered a default: absent reads false.
    public static let favoritesShowsCollapsedSections = Setting.bool("FavoritesShowCollapsedSections", default: false)

    /// `favorites_unread_only` (new, #1058): the Favoris « Non lus / Tous » button. Legacy has no such filter. Absent reads false
    /// (« Tous »). Device-only UI state, not synced.
    public static let favoritesUnreadOnly = Setting.bool("favorites_unread_only", default: false)

    /// `HFRswiftGlobalTopicListFlag` (`MainWindow.swift:305` @ 87fe0d1c, `ForumTopicsListView`): the last Tous / Favoris / Suivis / Lus
    /// choice, one for every forum. An unknown value reads as "Tous", like legacy's `?? .all`. Device-only UI state.
    public static let topicListFlag = Setting.integerEnum("HFRswiftGlobalTopicListFlag", default: TopicListFlag.all)

    // MARK: Interface

    /// `compact_mode`.
    public static let compactMode = Setting.bool("compact_mode", default: false)
    /// `tabbar_minimize_on_scroll`.
    public static let tabBarMinimizesOnScroll = Setting.bool("tabbar_minimize_on_scroll", default: true)
    /// `text_size_scale`: « Taille du texte », 100 (default), 110, 120 or 130 (`AppTextSizeScale`, `Common.swift:283-304` @ 87fe0d1c);
    /// replaces the three legacy size keys (see `LegacySettingsNormalizer`). An unknown value reads as 100.
    public static let textSizeScale = Setting.integerEnum("text_size_scale", default: TextSizeScale.percent100)
    /// `topic_page_swipe_navigation` (default on): a horizontal swipe changes the reader's page (`Common.swift:235-237` of
    /// legacy `master` @21173e7, absent from `2440d79`).
    public static let topicPageSwipe = Setting.bool("topic_page_swipe_navigation", default: true).synced
    /// `haptics`: tolerant of numbers and strings (`AppHaptics.isEnabled`).
    public static let haptics = Setting.bool("haptics", default: true)
    /// `landscape_mode`: any stored string other than `none` allows rotation, like the legacy `rawValue != "none"` test.
    public static let landscapeMode = Setting.stringEnum(
        "landscape_mode",
        default: LandscapeMode.galerieMessage,
        fallback: { _ in .galerieMessage }
    )
    /// `icon`: the `AppIconOption` raw value (`superblue`, `classic`, …), default `superblue` (`AppSettingsView.swift:99` @ 87fe0d1c).
    /// A value that is no option reads as the default (`AppIconOption.current`).
    public static let appIconName = Setting.string("icon", default: "superblue")
    /// `mp_badge_enabled`.
    public static let privateMessageBadge = Setting.bool("mp_badge_enabled", default: true)
    /// `HFRswiftStartupScreen` (`Common.swift:32-37`): an unknown value falls back to the favourites default, like
    /// `AppStartupScreen.rootTab(for:)`. Added by LOT-119, which owns the settings screen.
    public static let startupScreen = Setting.stringEnum("HFRswiftStartupScreen", default: StartupScreen.favorites).synced
    /// `mp_list_display` (LOT-171, new key; retired by #899, now read only to seed `mp_list_segment`): "Tout en un" (`single`,
    /// default) or "Deux listes" (`split`). An unknown value reads as the default.
    public static let mpListDisplay = Setting.stringEnum("mp_list_display", default: MPListDisplay.single).synced
    /// `reply_button_behavior` (`AppReplyButtonBehavior`, `Common.swift:261-281` @ 87fe0d1c): `quick` (default, legacy's), `forum`
    /// or `hidden`. An unknown value reads as the default. Added by LOT-086; legacy's default again since #1903.
    public static let replyButtonBehavior = Setting.stringEnum("reply_button_behavior", default: ReplyButtonBehavior.quick).synced
    /// `open_links_in_default_browser` (`Common.swift:239-241`): follow external links in the system browser instead of
    /// the in-app one. Added by LOT-119.
    public static let opensLinksInDefaultBrowser = Setting.bool("open_links_in_default_browser", default: false).synced

    // MARK: Theme

    /// `auto_theme`: 0 manual, 3 follow the system; any other stored value is normalised to the system mode
    /// (`normalizeThemeDefaultsIfNeeded`, `Common.swift:276-283`).
    public static let autoTheme = Setting.integerEnum("auto_theme", default: AutoThemeMode.system, fallback: { _ in .system }).synced
    /// `theme`: the manual variant; legacy treats anything but 1 as light (`Common.swift:316-318`).
    public static let manualTheme = Setting.integerEnum("theme", default: ThemeVariant.light, fallback: { _ in .light }).synced
    /// `theme_style`.
    public static let themeStyle = Setting.integerEnum("theme_style", default: ThemeStyle.modern).synced
    /// `theme_day_color_action`: nil means the computed default.
    public static let dayActionColor = colorSetting("theme_day_color_action")
    /// `theme_night_color_action`.
    public static let nightActionColor = colorSetting("theme_night_color_action")
    /// `theme_day_color_love`.
    public static let dayLoveColor = colorSetting("theme_day_color_love")
    /// `theme_night_color_love`.
    public static let nightLoveColor = colorSetting("theme_night_color_love")
    /// `theme_day_color_superfavori`.
    public static let daySuperFavoriteColor = colorSetting("theme_day_color_superfavori")
    /// `theme_night_color_superfavori`.
    public static let nightSuperFavoriteColor = colorSetting("theme_night_color_superfavori")
    /// `theme_night_brightness`: nil means the computed default.
    public static let nightBrightness = Setting.optionalDouble("theme_night_brightness").synced

    // MARK: Messages

    /// `blacklist_hide_pseudo`: hide blocklisted posts entirely (wire key keeps the legacy name).
    public static let hideBlocklistedPosts = Setting.bool("blacklist_hide_pseudo", default: false).synced
    /// `filter_posts_quotes`.
    public static let quoteFilterExceptions = Setting(
        key: "filter_posts_quotes",
        defaultValue: QuoteFilterExceptions.standard,
        decode: { SettingCoercion.string($0).map(QuoteFilterExceptions.init(storedString:)) },
        encode: { .string($0.storedString) }
    ).synced
    /// `filter_posts_min_quotes`: a value <= 0 reads as 3 (`ParseMessagesOperation.m:341-343`).
    public static let quoteFilterMinimumCount = Setting.int("filter_posts_min_quotes", default: 3, isValid: { $0 > 0 }).synced
    /// `size_smileys`: `double` (default) or `default`; the legacy test is `isEqualToString:@"double"`.
    public static let doubleSizeSmileys = Setting(
        key: "size_smileys",
        defaultValue: true,
        decode: { SettingCoercion.string($0).map { $0 == "double" } },
        encode: { .string($0 ? "double" : "default") }
    )
    /// `display_sig`: `yes`/`no`; the legacy test is `isEqualToString:@"yes"`.
    public static let displaySignatures = Setting(
        key: "display_sig",
        defaultValue: false,
        decode: { SettingCoercion.string($0).map { $0 == "yes" } },
        encode: { .string($0 ? "yes" : "no") }
    ).synced
    /// `display_images`. Legacy forces `yes` at every launch with no UI (`Classes/HFRplusAppDelegate.m:118-119` @ 87fe0d1c); the
    /// reader always loads images and does not read this key (#1898).
    public static let displayImages = Setting.stringEnum("display_images", default: ImageDisplayMode.always)

    // MARK: Private messages storage

    /// `mpstorage_active`: MPStorage synchronisation switch (off by default).
    public static let mpStorageActive = Setting.bool("mpstorage_active", default: false)
    /// `mpstorage_last_rw`: time of the last synchronisation; legacy `-` reads as nil. Legacy never persisted it (E §7.1).
    public static let mpStorageLastSync = Setting<Date?>(
        key: "mpstorage_last_rw",
        defaultValue: nil,
        decode: { SettingCoercion.string($0).flatMap(LastSyncDate.date(from:)) },
        encode: { $0.map { .string(LastSyncDate.string(from: $0)) } }
    )

    // MARK: Alertes Qualitay

    /// `last_check_aq`: when the Alertes Qualitay list was last shown, the "new since" of the Plus badge (legacy
    /// `AQPlusView.swift:41-50`, `Classes/AQTableViewController.m:71, 222, 300` @ 87fe0d1c). Device only (ADR 0013). Legacy stored a
    /// `Date` object, which this store cannot read: it reads as nil (never checked, so everything is new once), then the key holds
    /// seconds since 1970.
    public static let aqLastCheck = Setting<Date?>(
        key: "last_check_aq",
        defaultValue: nil,
        decode: {
            guard case .double(let seconds) = $0, seconds.isFinite else { return nil }
            return Date(timeIntervalSince1970: seconds)
        },
        encode: { $0.map { .double($0.timeIntervalSince1970) } }
    )

    // MARK: Search and rehost

    /// `recherche_categorie`: last category chosen in the search form (default 13, Discussions).
    public static let searchCategory = Setting(
        key: "recherche_categorie",
        defaultValue: CategoryID.forum(13),
        decode: { SettingCoercion.string($0).flatMap { CategoryID(queryValue: $0) } },
        encode: { .string($0.queryValue) }
    )
    /// `rehost_use_link`.
    public static let rehostLinkMode = Setting.integerEnum("rehost_use_link", default: RehostLinkMode.imageWithLink).synced
    /// `rehost_resize_before_upload`.
    public static let rehostMaxDimension = Setting.integerEnum("rehost_resize_before_upload", default: RehostMaxDimension.px1200).synced

    // MARK: Legacy keys

    /// Keys the legacy app removed at launch and the new app never reads (`removeDeprecatedThemeKeysIfNeeded`).
    public static let deprecatedKeys = ["force_manual_theme", "auto_theme_day_time", "auto_theme_night_time"]
    /// Pre-`text_size_scale` topic size, read once by the migration (`AppSettingsView.swift:325-335`).
    public static let legacyTopicTextSizeKey = "size_text_topics"
    /// Retired in-app text size in percent (#1903): legacy never had it; read once by the migration to `text_size_scale`.
    public static let legacyTextSizePercentKey = "text_size_percent"

    /// Every setting of the catalogue with its scope, in catalogue order.
    public static let all: [any CatalogueSetting] = [
        favoritesSource, favoritesGroupedByCategory, favoritesAutoRefresh, favoritesShowsCollapsedSections, favoritesUnreadOnly,
        topicListFlag, compactMode,
        tabBarMinimizesOnScroll, textSizeScale, haptics, landscapeMode, appIconName,
        privateMessageBadge, startupScreen, mpListDisplay, replyButtonBehavior,
        opensLinksInDefaultBrowser, topicPageSwipe,
        autoTheme, manualTheme, themeStyle, dayActionColor, nightActionColor, dayLoveColor, nightLoveColor, daySuperFavoriteColor,
        nightSuperFavoriteColor, nightBrightness, hideBlocklistedPosts, quoteFilterExceptions,
        quoteFilterMinimumCount, doubleSizeSmileys, displaySignatures, displayImages, mpStorageActive,
        mpStorageLastSync, aqLastCheck, searchCategory, rehostLinkMode, rehostMaxDimension
    ]

    /// Every key of the catalogue, for tests and diagnostics.
    public static let allKeys: [String] = all.map(\.key)

    /// The keys that sync through the iCloud key-value store (ADR 0013 matrix E).
    public static let syncedKeys: Set<String> = Set(all.filter { $0.scope == .synced }.map(\.key))

    /// The 6 theme colours sync unchanged (ADR 0013 §8, theme parity), like `theme_night_brightness`, the seventh key.
    private static func colorSetting(_ key: String) -> Setting<ThemeColor?> {
        Setting(
            key: key,
            defaultValue: nil,
            scope: .synced,
            decode: { SettingCoercion.string($0).flatMap { ThemeColor(serialized: $0) } },
            encode: { $0.map { .string($0.serialized) } }
        )
    }
}
