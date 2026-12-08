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
    /// `text_size_scale`: replaces the three legacy size keys (see `LegacySettingsNormalizer`).
    public static let textSizeScale = Setting.integerEnum("text_size_scale", default: TextSizeScale.percent100)
    /// `text_size_percent` (LOT-119, operator decision 2026-10-28): in-app text size in percent, an offset on top of Dynamic
    /// Type. Goes below 100 for a denser display; stored values are clamped to `textSizePercentRange`. Absent, a legacy
    /// `text_size_scale` is the starting point (`textSizePercent(from:)`).
    public static let textSizePercent = Setting(
        key: "text_size_percent",
        defaultValue: 100,
        decode: { SettingCoercion.int($0).map { min(max($0, textSizePercentRange.lowerBound), textSizePercentRange.upperBound) } },
        encode: { .int($0) }
    )
    /// Bounds of `textSizePercent`, in steps of `textSizePercentStep`.
    public static let textSizePercentRange = 70...130
    /// Slider step of `textSizePercent`.
    public static let textSizePercentStep = 5
    /// The text size to show: `text_size_percent` when stored, else the legacy `text_size_scale`, else 100.
    public static func textSizePercent(from store: any SettingsStore) -> Int {
        store.rawValue(forKey: textSizePercent.key) == nil
            ? store.value(for: textSizeScale).rawValue
            : store.value(for: textSizePercent)
    }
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
    /// `icon`: the `AppIconOption` raw value (`superblue`, `classic`, `glass-h`, …). Nothing stored reads as `glass-h`, « H plein
    /// cadre » (#1663, operator 2026-12-04); a stored `superblue` is « Défaut », now an alternate icon.
    public static let appIconName = Setting.string("icon", default: "glass-h")
    /// `icon_previous` (LOT-189, new key): the `icon` value an app-chosen dated icon replaced, for the "Revenir à l'icône
    /// précédente ?" question. Nothing stored when no dated icon is active. A property of the device: never synced.
    public static let appIconPrevious = Setting.optionalString("icon_previous")
    /// `icon_revert_asked` (LOT-189, new key): `<icon>:<year>` of the dated-icon window whose end the question was already
    /// asked for, so it is asked once per season. A property of the device: never synced.
    public static let appIconRevertAsked = Setting.optionalString("icon_revert_asked")
    /// `mp_badge_enabled`.
    public static let privateMessageBadge = Setting.bool("mp_badge_enabled", default: true)
    /// `mp_check_interval` (LOT-140, new key): the minimum delay between two background MP checks, in minutes, `0` for none.
    /// An unknown value reads as the default, 30 minutes. A property of the device: never synced.
    public static let mpCheckInterval = Setting.integerEnum("mp_check_interval", default: MPCheckInterval.thirtyMinutes)
    /// `mp_notifications_enabled` (#1060, new key): « Notifications » of Réglages › Notifications MP; off, the background
    /// check shows no notification (the badge follows `mp_badge_enabled`). Absent before #1060: reads as on. Never synced.
    public static let mpNotificationsEnabled = Setting.bool("mp_notifications_enabled", default: true)
    /// `app_lock_enabled` (LOT-173, new key): lock the app behind Face ID / the device code. A property of the device:
    /// never synced.
    public static let appLockEnabled = Setting.bool("app_lock_enabled", default: false)
    /// `app_lock_grace_seconds` (LOT-173, new key): time in the background before the lock applies again, 0, 60 or 300;
    /// any other value reads as 0 (lock at once). Never synced.
    public static let appLockGraceSeconds = Setting.int("app_lock_grace_seconds", default: 0, isValid: { [0, 60, 300].contains($0) })
    /// `HFRswiftStartupScreen` (`Common.swift:32-37`): an unknown value falls back to the favourites default, like
    /// `AppStartupScreen.rootTab(for:)`. Added by LOT-119, which owns the settings screen.
    public static let startupScreen = Setting.stringEnum("HFRswiftStartupScreen", default: StartupScreen.favorites).synced
    /// `mp_list_display` (LOT-171, new key; retired by #899, now read only to seed `mp_list_segment`): "Tout en un" (`single`,
    /// default) or "Deux listes" (`split`). An unknown value reads as the default.
    public static let mpListDisplay = Setting.stringEnum("mp_list_display", default: MPListDisplay.single).synced
    /// `reply_button_behavior` (`master` @21173e7 `Common.swift:243-263`, added after 2440d79): `forum` (default, #1016),
    /// `quick` or `hidden`. Only an absent key takes the default (legacy's was `quick`, a deliberate change): a stored
    /// `quick` is kept. An unknown value reads as the default. Added by LOT-086.
    public static let replyButtonBehavior = Setting.stringEnum("reply_button_behavior", default: ReplyButtonBehavior.forum).synced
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
    /// `theme_dark_style` (LOT-122, new): standard, darker or OLED black dark surfaces. Device-only: whether black saves power
    /// or smears is a property of the screen (ADR 0013 matrix E).
    public static let darkStyle = Setting.integerEnum("theme_dark_style", default: DarkStyle.standard)
    /// `theme_light_style` (#1213, new): Blanc (today's light look) or Doux (warm, low glare). Device-only, like the dark style: how a
    /// screen looks in light is a property of the screen (ADR 0013 matrix E).
    public static let lightStyle = Setting.integerEnum("theme_light_style", default: LightStyle.blanc)
    /// `theme_id` (LOT-188, new): the theme of the gallery (THEMES.md); nothing stored reads as « OG clair »
    /// (#1663), an id no bundled theme has as Legacy, and is left in the store. Device-only, like the dark style (ADR 0013 matrix E).
    public static let themeID = Setting.optionalString("theme_id")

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
    /// `embedded_videos`. Synced like `display_sig` (operator, 2026-11-29, #1148; ADR 0013 Amendment 6).
    public static let embeddedVideos = Setting.stringEnum("embedded_videos", default: EmbeddedVideosMode.inlinePlayer).synced
    /// `display_sig`: `yes`/`no`; the legacy test is `isEqualToString:@"yes"`.
    public static let displaySignatures = Setting(
        key: "display_sig",
        defaultValue: false,
        decode: { SettingCoercion.string($0).map { $0 == "yes" } },
        encode: { .string($0 ? "yes" : "no") }
    ).synced
    /// `display_images`. Legacy forced `yes` at every launch with no UI; here `yes` is the default, so images always load (#902).
    /// The key is read only behind Réglages › Expérimental › « Chargement des images » (`experimentalImageLoadingChoice`),
    /// whose picker writes it; a value an earlier build stored is ignored while that option is off, and replaced by `yes` at
    /// its first activation (#1003, `experimentalImageLoadingChoiceStarted`).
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

    // MARK: Seasons (LOT-166)

    /// `season.automatic` (new): a seasonal theme is switched on at its first launch (THEMES.md §5). Device-only, like the dark style.
    public static let seasonalThemesAutomatic = Setting.bool("season.automatic", default: true)
    /// `season.animations` (new): seasonal animations play (THEMES.md §4); off counts as Reduce Motion. Device-only.
    public static let seasonalAnimations = Setting.bool("season.animations", default: true)
    /// `season.fir` (#1616): « Sapin et cadeau ». The fir was removed (operator, 2026-12-04, #1652): the key is no longer shown nor
    /// read by the app, and stays here so a store written by a build that had it still decodes. Device-only.
    public static let seasonalFir = Setting.bool("season.fir", default: true)
    /// `season.noel.activeYear` (new): the season whose Noël theme is on, so a theme left on any number of years ago is restored.
    public static let noelActiveYear = Setting<Int?>(
        key: "season.noel.activeYear", defaultValue: nil, decode: { SettingCoercion.int($0) }, encode: { $0.map { .int($0) } }
    )
    /// `season.samain.activeYear` (LOT-191, new): the season whose Spooktober theme is on, so a theme left on any number of years
    /// ago is restored. Device-only.
    public static let samainActiveYear = Setting<Int?>(
        key: "season.samain.activeYear", defaultValue: nil, decode: { SettingCoercion.int($0) }, encode: { $0.map { .int($0) } }
    )

    // MARK: Experimental (#903)

    /// `experimental.modernComposer` (new, #903/#904): the compact composer docked on the keyboard on an iPhone. Off by default
    /// since #855 (operator, 2026-11-14): the default is legacy's full-screen composer. Device-only.
    public static let experimentalModernComposer = Setting.bool("experimental.modernComposer", default: false)
    /// `experimental.searchTab` (new, #903/#896): a fifth tab, Recherche. Device-only.
    public static let experimentalSearchTab = Setting.bool("experimental.searchTab", default: false)
    /// `experimental.mpDarkTopic` (new, #1014): « MP multiples → dark topic », the page read in the MP list from the storage
    /// thread. Off by default; it replaces #859's per-function option, whose key `legacyExperimentalMPStorageSwitchesKey` the
    /// launch migration moves here. Device-only.
    public static let experimentalMPDarkTopic = Setting.bool("experimental.mpDarkTopic", default: false)
    /// `experimental.denseRows` (new, #903/#905): the dense topic and MP rows (#905, #973). Device-only.
    public static let experimentalDenseRows = Setting.bool("experimental.denseRows", default: false)
    /// `experimental.imageLoadingChoice` (new, #903/#902): the Jamais / Wi-Fi uniquement / Toujours choice of image loading.
    /// Device-only.
    public static let experimentalImageLoadingChoice = Setting.bool("experimental.imageLoadingChoice", default: false)
    /// `experimental.pageBubble` (new, #903/#1690): the « N / M » page bubble at the end of the reader's page. Off by default
    /// (operator, 2026-12-07): the bar is legacy's, without it. Device-only.
    public static let experimentalPageBubble = Setting.bool("experimental.pageBubble", default: false)
    /// `experimental.uploaderV2` (new, #903/#1754): « Uploader img3 v2 », a retention chosen at upload, the remaining lifetime
    /// in the history and a delete through the host's link (ADR 0013 Amendment 8). Off by default. Device-only.
    public static let experimentalUploaderV2 = Setting.bool("experimental.uploaderV2", default: false)
    /// `experimental.imageLoadingChoice.started` (new, #1003): « Chargement des images » was turned on once since #1003, so
    /// its first activation has reset the choice to « Toujours » and later ones keep the member's. Absent or unreadable reads
    /// as false: the next activation is a first one. Device-only.
    public static let experimentalImageLoadingChoiceStarted = Setting.bool("experimental.imageLoadingChoice.started", default: false)

    // MARK: Legacy keys

    /// Keys the legacy app removed at launch and the new app never reads (`removeDeprecatedThemeKeysIfNeeded`).
    public static let deprecatedKeys = ["force_manual_theme", "auto_theme_day_time", "auto_theme_night_time"]
    /// `experimental.mpStorageSwitches` (#859, retired by #1014): read once by the launch migration, then removed.
    public static let legacyExperimentalMPStorageSwitchesKey = "experimental.mpStorageSwitches"
    /// Pre-`text_size_scale` topic size, read once by the migration (`AppSettingsView.swift:325-335`).
    public static let legacyTopicTextSizeKey = "size_text_topics"

    /// Every setting of the catalogue with its scope, in catalogue order.
    public static let all: [any CatalogueSetting] = [
        favoritesSource, favoritesGroupedByCategory, favoritesAutoRefresh, favoritesShowsCollapsedSections, favoritesUnreadOnly,
        topicListFlag, compactMode,
        tabBarMinimizesOnScroll, textSizeScale, textSizePercent, haptics, landscapeMode, appIconName,
        appIconPrevious, appIconRevertAsked,
        privateMessageBadge, mpCheckInterval, mpNotificationsEnabled, startupScreen, mpListDisplay, replyButtonBehavior,
        opensLinksInDefaultBrowser, topicPageSwipe,
        autoTheme, manualTheme, themeStyle, dayActionColor, nightActionColor, dayLoveColor, nightLoveColor, daySuperFavoriteColor,
        nightSuperFavoriteColor, nightBrightness, darkStyle, lightStyle, themeID, hideBlocklistedPosts, quoteFilterExceptions,
        quoteFilterMinimumCount, doubleSizeSmileys, embeddedVideos, displaySignatures, displayImages, mpStorageActive,
        mpStorageLastSync, aqLastCheck, searchCategory, rehostLinkMode, rehostMaxDimension, appLockEnabled, appLockGraceSeconds,
        seasonalThemesAutomatic, seasonalAnimations, seasonalFir, noelActiveYear, samainActiveYear, experimentalModernComposer,
        experimentalSearchTab,
        experimentalMPDarkTopic, experimentalDenseRows, experimentalImageLoadingChoice, experimentalImageLoadingChoiceStarted,
        experimentalPageBubble, experimentalUploaderV2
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
