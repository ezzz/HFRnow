import HFRModels
import HFRStorage
import SwiftUI

// Port of HFRswift/Swift/AppSettingsView.swift (AppSettingsView) @ 87fe0d1c: legacy's sections, rows and order (`:374-596`, #1903).
// Differences: the rows are built from the app's models; « Liste noire » and « Liste blanche » need the reader's lists.
/// The settings screen (LOT-119), legacy's « Réglages »: Général, Thème, Sujets, Filtrer les posts, Notifications MP, Stockage MP,
/// Maintenance and À propos, in that order.
struct SettingsView: View {
    /// The app's one settings model: a change here re-renders every screen at once (LOT-169).
    @Environment(GeneralSettingsModel.self) private var general
    /// The reader display rows of "Sujets" (LOT-106); the open reader follows the store, not this model.
    @State private var topics: TopicsSettingsModel
    /// The favourites options (LOT-124); only the settings here, the folded sections and super-favourites belong to the Favoris tab.
    @State private var favorites: FavoritesOptionsModel

    /// The reader services, for the offline list (LOT-139); nil hides its row (previews).
    private let reader: ReaderServices?
    /// Where the « Icône » row reads and writes the choice (`icon`).
    private let store: any SettingsStore
    /// The current account's MPStorage sync (LOT-130); nil when logged out.
    private let mpStorage: MPStorageSyncModel?
    /// Réglages › Notifications MP (LOT-140).
    @State private var notifications: MPNotificationSettingsModel
    /// "Maintenance" (LOT-120).
    @State private var maintenance = MaintenanceModel()
    @State private var titleVisibility = TitleVisibility()

    private var sectionSpacing: ListSectionSpacing {
        .custom(ListDensity(compactMode: general.compactMode).settingsSectionSpacing)
    }

    /// Whether the "Hors ligne" section and its saved topics are shown: never while offline save is disabled (#822).
    static var showsOfflineSection: Bool { OfflineSaveAvailability.isReachable }

    /// The offline services the "Hors ligne" section opens; nil hides it, even for a reader that carries some.
    static func offlineEntry(in reader: ReaderServices?) -> OfflineServices? {
        guard Self.showsOfflineSection, let offline = reader?.offline else { return nil }
        return offline
    }

    /// Reads the "Sujets" and Notifications MP values from `store`.
    init(store: any SettingsStore = UserDefaultsSettingsStore(), reader: ReaderServices? = nil, mpStorage: MPStorageSyncModel? = nil) {
        self.reader = reader
        self.mpStorage = mpStorage
        self.store = store
        _notifications = State(initialValue: MPNotificationSettingsModel(store: store))
        _topics = State(initialValue: TopicsSettingsModel(store: store))
        _favorites = State(initialValue: FavoritesOptionsModel(settings: store))
    }

    var body: some View {
        @Bindable var general = general
        Form {
            ScreenLargeTitle(title: "Réglages", visibility: titleVisibility)
            // Legacy's « Général » (`AppSettingsView.swift:374-418` @ 87fe0d1c), rows in its order.
            ThemedSection("Général") {
                Picker("Écran de démarrage", selection: $general.startupScreen) {
                    ForEach(StartupScreen.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Favoris", selection: $favorites.mode) {
                    Text("Drapeaux & Favoris").tag(FavoritesSource.flagsAndFavorites)
                    Text("Favoris uniquement").tag(FavoritesSource.favoritesOnly)
                }
                Toggle("Favoris triés par catégories", isOn: $favorites.groupedByCategory)
                Toggle("Actualisation automatique des favoris", isOn: $favorites.autoRefresh)
                Toggle("Mode compact", isOn: $general.compactMode)
                Toggle("Réduire la tab bar au scroll", isOn: $general.minimizesTabBarOnScroll)
                Picker("Taille du texte", selection: $general.textSize) {
                    ForEach(TextSizeScale.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Retours haptiques", isOn: $general.hapticsEnabled)
                Toggle("Rotation d’écran", isOn: $general.allowsRotation)
                DefaultBrowserRow(general: general)
                AppIconPickerRow(store: store)
            }
            // Legacy's « Thème » section (`AppSettingsView.swift:421-466, 587-589` @ 87fe0d1c, #1900).
            ThemeSettingsSection()
            // Legacy's « Sujets » (`AppSettingsView.swift:468-511` @ 87fe0d1c), rows in its order.
            ThemedSection("Sujets") {
                Picker("Style des messages", selection: $topics.messageStyle) {
                    ForEach(ThemeStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Masquer les pseudos blacklistés", isOn: $topics.hidesBlocklisted)
                Toggle("Swipe changement de page", isOn: $topics.swipesPages)
                ReplyButtonRow(topics: topics)
                if let lists = reader?.pseudoLists {
                    NavigationLink { PseudoListEditorView(kind: .blocklist, manager: lists) } label: {
                        Label("Liste noire", systemImage: "hand.raised")
                    }
                    NavigationLink { PseudoListEditorView(kind: .allowlist, manager: lists) } label: {
                        Label("Liste blanche", systemImage: "heart")
                    }
                }
                Picker("Afficher les signatures", selection: $topics.showsSignatures) {
                    Text("Oui").tag(true)
                    Text("Non").tag(false)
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
            MaintenanceSection(model: maintenance)
            // Legacy's version row (`AppSettingsView.swift:580-583` @ 87fe0d1c).
            ThemedSection("À propos") {
                LabeledContent("Version", value: AppVersion.current.display)
            }
        }
        // Legacy's section spacing: 8 compact, 14 regular (`AppSettingsView.swift:597` @ 87fe0d1c, #1849).
        .listSectionSpacing(sectionSpacing)
        // The Favoris tab's menu writes the same settings: show them as they are now (the Plus tab stays alive under the tab bar).
        .onAppear { favorites.reloadSettings() }
        // One measure per appearance of the screen (legacy `AppSettingsView.swift:606-607`), not one per row of the section.
        .task { await maintenance.refreshCacheStorage() }
        .screenTitle("Réglages", style: .largeThenInline, visibility: titleVisibility)
    }
}

#Preview("Réglages") {
    ThemedNavigationStack { SettingsView() }
        .environment(GeneralSettingsModel(store: InMemorySettingsStore()))
        .environment(ThemeSettingsModel(store: InMemorySettingsStore()))
        .environment(AccountsModel.preview())
}
