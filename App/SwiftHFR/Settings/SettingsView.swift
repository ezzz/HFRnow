import HFRModels
import HFRStorage
import SwiftUI

// Port of HFRswift/Swift/AppSettingsView.swift (AppSettingsView) @ 2440d79. Differences: each section comes with its lot; only "Général"
// for now; "Expérimental" at the end (#903, no legacy counterpart).
/// What a settings row leads to. Later lots add their cases here (theme: LOT-121, icon: LOT-123) and replace their
/// case's placeholder in `SettingsDestinationView`, so the shell does not change again.
enum SettingsDestination: Hashable {
    case theme
    case icon

    /// Row label.
    var title: String {
        switch self {
        case .theme: "Thème"
        case .icon: "Icône"
        }
    }

    var symbol: String {
        switch self {
        case .theme: "paintpalette"
        case .icon: "app.dashed"
        }
    }
}

/// The settings screen (LOT-119): the "Général" section and the entry points of the sections other lots fill in.
struct SettingsView: View {
    /// The app's one settings model: a change here re-renders every screen at once (LOT-169).
    @Environment(GeneralSettingsModel.self) private var general
    /// The Réglages › Expérimental switches (#903); nil hides the section (previews).
    @Environment(ExperimentalSettings.self) private var experimental: ExperimentalSettings?
    /// The theme, to know whether Legacy's spacing applies; nil (previews, hosted tests) reads as a themed variant.
    @Environment(ThemeSettingsModel.self) private var theme: ThemeSettingsModel?
    /// The reader display rows of "Sujets" (LOT-106); the open reader follows the store, not this model.
    @State private var topics: TopicsSettingsModel
    /// The favourites options (LOT-124); only the settings here, the folded sections and super-favourites belong to the Favoris tab.
    @State private var favorites: FavoritesOptionsModel

    /// The reader services, for the offline list (LOT-139); nil hides its row (previews).
    private let reader: ReaderServices?
    /// Where the icon screen reads and writes the choice (`icon`).
    private let store: any SettingsStore
    /// The current account's MPStorage sync (LOT-130); nil when logged out.
    private let mpStorage: MPStorageSyncModel?
    /// Réglages › Notifications MP (LOT-140, #1060): owned here, so the checks against iOS hang on the `Form`, not on a lazy row.
    @State private var notifications: MPNotificationSettingsModel
    /// "Maintenance" (LOT-120).
    @State private var maintenance = MaintenanceModel()
    @State private var titleVisibility = TitleVisibility()

    private var sectionSpacing: ListSectionSpacing {
        let density = ListDensity(compactMode: general.compactMode)
        return density.settingsSectionSpacing(isLegacyTheme: theme?.theme.isLegacy ?? false).map { .custom($0) } ?? .default
    }

    /// Whether the "Hors ligne" section and its saved topics are shown: never while offline save is disabled (#822).
    static var showsOfflineSection: Bool { OfflineSaveAvailability.isReachable }

    /// The offline services the "Hors ligne" section opens; nil hides it, even for a reader that carries some.
    static func offlineEntry(in reader: ReaderServices?) -> OfflineServices? {
        guard Self.showsOfflineSection, let offline = reader?.offline else { return nil }
        return offline
    }

    /// Reads the "Sujets" values from `store`; `notifications` replaces the Notifications MP model built from it (tests).
    init(
        store: any SettingsStore = UserDefaultsSettingsStore(), reader: ReaderServices? = nil, mpStorage: MPStorageSyncModel? = nil,
        notifications: MPNotificationSettingsModel? = nil
    ) {
        self.reader = reader
        self.mpStorage = mpStorage
        self.store = store
        _notifications = State(initialValue: notifications ?? MPNotificationSettingsModel(store: store))
        _topics = State(initialValue: TopicsSettingsModel(store: store))
        _favorites = State(initialValue: FavoritesOptionsModel(settings: store))
    }

    var body: some View {
        @Bindable var general = general
        Form {
            ScreenLargeTitle(title: "Réglages", visibility: titleVisibility)
            ThemedSection("Général") {
                Picker("Écran de démarrage", selection: $general.startupScreen) {
                    ForEach(StartupScreen.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Favoris", selection: $favorites.mode) {
                    Text("Drapeaux & Favoris").tag(FavoritesSource.flagsAndFavorites)
                    Text("Favoris uniquement").tag(FavoritesSource.favoritesOnly)
                }
                Toggle("Favoris triés par catégories", isOn: $favorites.groupedByCategory)
                Toggle("Afficher les sections repliées et vides", isOn: $favorites.showsCollapsedSections)
                Toggle("Actualisation automatique des favoris", isOn: $favorites.autoRefresh)
                Toggle("Rotation d’écran", isOn: $general.allowsRotation)
                Toggle("Retours haptiques", isOn: $general.hapticsEnabled)
                DefaultBrowserRow(general: general)
            }
            // #1686: every display setting in one place. Legacy keeps « Thème » as its own section after « Général » and the text
            // size, compact mode and tab bar inside « Général » (`AppSettingsView.swift:376, 422` @ 87fe0d1c).
            ThemedSection("Affichage") {
                NavigationLink { SettingsDestinationView(destination: .theme) } label: {
                    Text(SettingsDestination.theme.title)
                }
                TextSizeRow(general: general)
                Toggle("Mode compact", isOn: $general.compactMode)
                Toggle("Réduire la tab bar au scroll", isOn: $general.minimizesTabBarOnScroll)
                NavigationLink { SettingsDestinationView(destination: .icon, store: store) } label: {
                    Text(SettingsDestination.icon.title)
                }
            }
            ThemedSection("Filtrer les posts") {
                FilterMinimumQuotesRow(general: general)
                Toggle("Inclure les pseudos whitelistés", isOn: $general.filterIncludesAllowlist)
            }
            MPNotificationSettingsSection(model: notifications)
            MPStorageSettingsSection(model: mpStorage)
            // DISABLED(offline, #822): kept for a later design (#846), not reachable
            if let reader, let offline = Self.offlineEntry(in: reader) {
                ThemedSection("Hors ligne") {
                    NavigationLink { OfflineTopicsView(offline: offline, services: reader) } label: {
                        Label("Sujets enregistrés", systemImage: "arrow.down.circle")
                    }
                }
            }
            ThemedSection("Sujets") {
                Picker("Style des messages", selection: $topics.messageStyle) {
                    ForEach(ThemeStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                StylePreview(style: topics.messageStyle)
                Toggle("Afficher les signatures", isOn: $topics.showsSignatures)
                Picker("Vidéos", selection: $topics.embedsVideos) {
                    Text("Intégrée").tag(true)
                    Text("Lien").tag(false)
                }
                Toggle("Masquer les pseudos blacklistés", isOn: $topics.hidesBlocklisted)
                if let lists = reader?.pseudoLists {
                    NavigationLink { PseudoListEditorView(kind: .blocklist, manager: lists) } label: {
                        Label("Liste noire", systemImage: "hand.raised")
                    }
                    NavigationLink { PseudoListEditorView(kind: .allowlist, manager: lists) } label: {
                        Label("Liste blanche", systemImage: "heart")
                    }
                }
                Toggle("Swipe changement de page", isOn: $topics.swipesPages)
                ReplyButtonRow(topics: topics)
            }
            SecuritySettingsSections()
            MaintenanceSection(model: maintenance)
            ThemedSection("À propos") {
                VersionRow()
            }
            if let experimental { ExperimentalSettingsSection(settings: experimental) }
        }
        // Legacy's section spacing: 8 compact, 14 regular under the Legacy theme (`AppSettingsView.swift:597` @ 87fe0d1c, #1849).
        .listSectionSpacing(sectionSpacing)
        // The Favoris tab's menu writes the same settings: show them as they are now (the Plus tab stays alive under the tab bar).
        .onAppear { favorites.reloadSettings() }
        // One measure per appearance of the screen (legacy `AppSettingsView.swift:606-607`), not one per row of the section.
        .task { await maintenance.refreshCacheStorage() }
        .mpNotificationPermissionChecks(notifications)
        .screenTitle("Réglages", style: .largeThenInline, visibility: titleVisibility)
    }
}

/// The screen behind a settings row. Rows link to it directly, not by value: on iPhone the settings screen is presented by
/// the Plus stack's `navigationDestination(item:)`, and a value pushed from such a screen never resolves.
struct SettingsDestinationView: View {
    let destination: SettingsDestination
    /// The store of the settings the destination edits.
    var store: any SettingsStore = UserDefaultsSettingsStore()

    var body: some View {
        destinationContent.appScreenBackground()
    }

    @ViewBuilder private var destinationContent: some View {
        switch destination {
        case .theme:
            ThemeSettingsView()
        case .icon:
            AppIconSettingsView(store: store)
        }
    }
}

#Preview("Réglages") {
    ThemedNavigationStack { SettingsView() }
        .environment(GeneralSettingsModel(store: InMemorySettingsStore()))
        .environment(ExperimentalSettings(store: InMemorySettingsStore()))
        .environment(ThemeSettingsModel(store: InMemorySettingsStore()))
        .environment(SeasonalThemeModel(store: InMemorySettingsStore()))
        .environment(AccountsModel.preview())
        .environment(AppLockModel.preview())
}

/// The « Taille du texte » slider (#1211): the percentage follows the finger here only; the setting, and with it every screen's type
/// scale, changes once on release, as each tick used to rebuild the whole app.
private struct TextSizeRow: View {
    let general: GeneralSettingsModel
    @State private var draft = SliderDraft<Double>()

    var body: some View {
        let percent = Int(draft.shown(saved: Double(general.textSizePercent)).rounded())
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent("Taille du texte", value: "\(percent) %")
                .accessibilityHidden(true) // the slider below speaks both
            DraftSlider(
                draft: $draft, saved: Double(general.textSizePercent),
                range: Double(SettingKey.textSizePercentRange.lowerBound)...Double(SettingKey.textSizePercentRange.upperBound),
                step: Double(SettingKey.textSizePercentStep)
            ) { general.textSizePercent = Int($0.rounded()) }
            .accessibilityLabel("Taille du texte")
            .accessibilityValue("\(percent) %")
        }
    }
}
