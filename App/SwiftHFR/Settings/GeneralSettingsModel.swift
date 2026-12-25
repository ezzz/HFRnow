import HFRModels
import HFRStorage
import Observation

// Port of HFRswift/Swift/AppSettingsView.swift (AppSettingsView, "Général" section) @ 2440d79. Differences: the start-screen and
// default-browser rows come from master; neither exists at 2440d79 (GAP-002, 150; UXD).
/// The "Général" settings, one instance for the whole app (`SwiftHFRApp` owns it): each property reads its legacy key at
/// creation and writes it back on every change, so what the screen shows is what the store holds (LOT-119).
///
/// Settings of other lots are not here: favourites options (LOT-124), the app icon (LOT-123, `AppIconSettingsModel`), theme (LOT-121),
/// blocklists (LOT-118), maintenance and about (LOT-120).
@MainActor
@Observable
final class GeneralSettingsModel {
    /// Where the app opens.
    var startupScreen: StartupScreen {
        didSet { if startupScreen != oldValue { store.set(startupScreen, for: SettingKey.startupScreen) } }
    }
    /// False locks an iPhone to portrait (`landscape_mode == none`); an iPad always rotates.
    var allowsRotation: Bool {
        didSet {
            guard allowsRotation != oldValue else { return }
            store.set(allowsRotation ? .galerieMessage : LandscapeMode.none, for: SettingKey.landscapeMode)
            rotationChanged()
        }
    }
    /// True opens external links in the system browser instead of the in-app one.
    var opensLinksInDefaultBrowser: Bool {
        didSet {
            if opensLinksInDefaultBrowser != oldValue { store.set(opensLinksInDefaultBrowser, for: SettingKey.opensLinksInDefaultBrowser) }
        }
    }
    /// « Taille du texte » (`text_size_scale`): Standard, +10 %, +20 % or +30 % over Dynamic Type (legacy `AppTextSizeScale`,
    /// `Common.swift:283-323` @ 87fe0d1c); every screen reads it as `textScale` (LOT-169).
    var textSize: TextSizeScale {
        didSet { if textSize != oldValue { store.set(textSize, for: SettingKey.textSizeScale) } }
    }
    /// Minimise the tab bar while scrolling (`tabbar_minimize_on_scroll`, default on). Read by the root tab bar (LOT-170).
    var minimizesTabBarOnScroll: Bool {
        didSet {
            if minimizesTabBarOnScroll != oldValue { store.set(minimizesTabBarOnScroll, for: SettingKey.tabBarMinimizesOnScroll) }
        }
    }
    /// Tighter Favoris rows and sections, tighter Réglages sections, as legacy (#2053).
    var compactMode: Bool {
        didSet { if compactMode != oldValue { store.set(compactMode, for: SettingKey.compactMode) } }
    }

    /// "Retours haptiques" (`haptics`, default on). Every haptic goes through `HapticFeedback`, which reads the store at each
    /// call, so a change applies at once (LOT-123).
    var hapticsEnabled: Bool {
        didSet { if hapticsEnabled != oldValue { store.set(hapticsEnabled, for: SettingKey.haptics) } }
    }

    /// The app-wide type scale of `textSize`.
    var textScale: TextScale { TextScale(percent: textSize.rawValue) }
    /// The density `compactMode` asks for, on the Favoris lists and in Réglages.
    var listDensity: ListDensity { ListDensity(compactMode: compactMode) }

    /// Filtrer les posts: how many times a post must be quoted to be kept (`filter_posts_min_quotes`, legacy choices 3, 4, 5,
    /// 7 and 10; a stored value of 0 or less reads as 3, as the filter does).
    var filterMinimumQuotes: Int {
        didSet {
            if filterMinimumQuotes != oldValue { store.set(filterMinimumQuotes, for: SettingKey.quoteFilterMinimumCount) }
        }
    }
    /// Filtrer les posts: keep the posts of allowlisted pseudos (`filter_posts_quotes` containing `wl`). Legacy writes
    /// `wl_pseudo` or `pseudo` (`AppSettingsView.swift:165-169`).
    var filterIncludesAllowlist: Bool {
        didSet {
            guard filterIncludesAllowlist != oldValue else { return }
            let stored: QuoteFilterExceptions = filterIncludesAllowlist ? .standard : [.mentionsOwnPseudo]
            store.set(stored, for: SettingKey.quoteFilterExceptions)
        }
    }

    /// The minimums the picker offers (legacy `filterPostsMinimumQuoteOptions`, `AppSettingsView.swift:157-163`).
    static let filterMinimumQuoteChoices = [3, 4, 5, 7, 10]

    /// The picker's choices, plus the stored value when it is none of them (a migrated setting), so the picker never shows
    /// a blank selection.
    var filterMinimumQuoteOptions: [Int] {
        Self.filterMinimumQuoteChoices.contains(filterMinimumQuotes)
            ? Self.filterMinimumQuoteChoices : (Self.filterMinimumQuoteChoices + [filterMinimumQuotes]).sorted()
    }

    @ObservationIgnored private let store: any SettingsStore
    @ObservationIgnored private let rotationChanged: @MainActor () -> Void

    /// Reads the current values from `store`. `rotationChanged` runs after the rotation switch, to re-apply the orientation.
    init(store: any SettingsStore, rotationChanged: @escaping @MainActor () -> Void = {}) {
        self.store = store
        self.rotationChanged = rotationChanged
        startupScreen = store.value(for: SettingKey.startupScreen)
        allowsRotation = store.value(for: SettingKey.landscapeMode) != .none
        opensLinksInDefaultBrowser = store.value(for: SettingKey.opensLinksInDefaultBrowser)
        textSize = store.value(for: SettingKey.textSizeScale)
        compactMode = store.value(for: SettingKey.compactMode)
        hapticsEnabled = store.value(for: SettingKey.haptics)
        minimizesTabBarOnScroll = store.value(for: SettingKey.tabBarMinimizesOnScroll)
        filterMinimumQuotes = store.value(for: SettingKey.quoteFilterMinimumCount)
        filterIncludesAllowlist = store.value(for: SettingKey.quoteFilterExceptions).contains(.allowlistedAuthors)
    }
}

extension TextSizeScale {
    /// Picker label, as legacy (`AppTextSizeScale.title`, `Common.swift:293-304` @ 87fe0d1c).
    var title: String {
        switch self {
        case .percent100: "Standard"
        case .percent110: "+10%"
        case .percent120: "+20%"
        case .percent130: "+30%"
        }
    }
}
