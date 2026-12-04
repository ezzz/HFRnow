import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1606: what every App Store screenshot shares: the real root models over fake data sources, the Swift theme in dark
/// appearance, a window of the screenshot's size, and the PNG written to `APPSTORE_SHOT_DIR`. No network: the data sources are
/// fakes and the reader is fed `AppStoreFixtures`' pages.
@MainActor
final class AppStoreRig {
    /// The folder the PNGs go to; nil (the suites are skipped) when the variable is not set.
    nonisolated static var folder: URL? {
        ProcessInfo.processInfo.environment["APPSTORE_SHOT_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    let theme: ThemeSettingsModel
    let experimental = ExperimentalSettings(store: InMemorySettingsStore())
    let general = GeneralSettingsModel(store: InMemorySettingsStore(), rotationChanged: {})
    let seasonal = SeasonalThemeModel(store: InMemorySettingsStore())
    let accounts = AccountsModel.preview()
    let appLock = AppLockModel.preview()
    let pages: FakeTopicPages
    let environment: AppEnvironment
    let root: RootModel

    /// The topic list a category opens (Catégories › Hardware).
    nonisolated static let categoryTopics = TopicListPage(
        topics: (0..<9).map { AppStoreFixtures.summary($0) }, navigation: PageNavigation(current: 1, last: 1)
    )

    /// `replies`: the pages carry a reply form and the app has a composer, so the reader draws its reply button (#1652's shots).
    init(initial: SidebarDestination, favoriteCount: Int = 9, replies: Bool = false) throws {
        let catalog = ThemeCatalog.bundled
        theme = ThemeSettingsModel(store: InMemorySettingsStore(), catalog: catalog)
        theme.select(try #require(catalog.themes.first { $0.id == "swift" }))
        theme.mode = .dark

        let data = FakeDataSource()
        data.forumHandler = { AppStoreFixtures.forumPage() }
        data.topicHandler = { _, _ in Self.categoryTopics }
        data.pathHandler = { _, _ in Self.categoryTopics }
        data.favoritesHandler = { _ in AppStoreFixtures.favorites(favoriteCount) }
        let pages = FakeTopicPages { target in
            var page = Self.readerPage(for: target)
            // The page's own answer link, as HFR prints it (`R61d`), so the reader offers a reply.
            if replies, let topic = page.topicID, case .forum(let category) = topic.category {
                page.answerURL = URL(
                    string: "https://forum.hardware.fr/message.php?config=hfr.inc&cat=\(category)&post=\(topic.topic)&page=1&p=1"
                )
            }
            return page
        }
        self.pages = pages
        let forums = ForumListModel(dataSource: data)
        let privateMessages = FakePrivateMessages()
        root = RootModel(
            forums: forums,
            categories: NavigationModel(dataSource: data, forums: forums, sessionIsLoggedIn: { true }, topicPages: pages),
            favorites: NavigationModel(
                dataSource: data, forums: forums, sessionIsLoggedIn: { true }, topicPages: pages,
                startupSource: TopicSource(mode: .flagsAndFavorites)
            ),
            messages: MessageListModel(source: privateMessages, isLoggedIn: { true }, topicPages: pages),
            store: InMemorySettingsStore(), initial: initial
        )
        let services = ReaderServices(
            imageFetcher: ReaderImageFetcher(transport: MockTransport(replies: [])),
            settings: .live(store: InMemorySettingsStore(), isOnWiFi: { true }),
            profiles: FakeUserProfiles([])
        )
        environment = AppEnvironment(
            session: HFRSession(), dataSource: data, visibility: ForumVisibility(), currentAccountName: nil, topicPages: pages,
            reader: services, privateMessages: privateMessages,
            composer: replies ? ComposerFixture.services(poster: ScriptedPoster([])) : nil, filteredPosts: .unavailable,
            favoriteStores: FavoritesStores(
                layout: FavoritesLayoutStore(persistence: InMemorySmallStorePersistence()),
                superFavorites: SuperFavoritesStore(persistence: InMemorySmallStorePersistence()), account: nil
            ),
            flagActions: nil, memberAvatars: nil,
            pseudoListsSnapshot: PseudoListsSnapshot(store: PseudoListStore(persistence: InMemoryPseudoListPersistence()), account: nil),
            blocklistChanges: nil, privateMessageCount: nil
        )
    }

    /// The reader page of a topic of `AppStoreFixtures.topics`: the lamp and pizza ones have their posts, the others one line.
    nonisolated private static func readerPage(for target: ReaderTarget) -> ReaderPage {
        guard case .topic(let id) = target.source else {
            return AppStoreFixtures.readerPage(topic: readerTopic, title: "", lastPage: 1, posts: [])
        }
        let index = id.topic - 28_500
        let topic = AppStoreFixtures.topics[min(max(index, 0), AppStoreFixtures.topics.count - 1)]
        let posts = index == 1 ? AppStoreFixtures.pizzaPosts : AppStoreFixtures.lampPosts
        let title = index == 0 ? "[Topic unique] Lampes de poche" : topic.title
        return AppStoreFixtures.readerPage(topic: id, title: title, lastPage: topic.page, posts: posts)
    }

    /// `view` with the app's own environment, as `SwiftHFRApp` builds it: the type scale, the Swift theme, the models.
    func themed<Content: View>(_ view: Content) -> some View {
        view
            .environment(accounts)
            .environment(general)
            .environment(appLock)
            .environment(seasonal)
            .environment(experimental)
            .appTypography(general.textScale, density: general.listDensity)
            .appTheme(theme, seasonal: nil)
    }

    /// The screens the store shows, each with the root and the idiom the shipped app decides for it.
    enum Screen {
        /// An iPhone in portrait: the tab bar root.
        case phone
        /// The iPhone Duo's inner screen in landscape (890 x 626, `ReaderCoverRailHostedTests.shape`): a `.phone` idiom that is
        /// regular in both dimensions, so `RootLayout` takes the split root with the Duo rules.
        case duoInner
        /// An iPad in portrait (820 x 1180): the sidebar root, the pager in the bottom bar.
        case pad

        var size: CGSize {
            switch self {
            case .phone: CGSize(width: 402, height: 874)
            case .duoInner: CGSize(width: 890, height: 626)
            case .pad: CGSize(width: 820, height: 1180)
            }
        }
    }

    /// A window showing the app's own `RootLayout` for `screen`, as `DuoComposerHost.hostedWindow` and `ReaderCoverRailHostedTests`
    /// build theirs: the layout decides the root, `rootHasTabBar`, the display kind and the side column. The simulator is an iPhone
    /// whose window stays compact whatever its frame, so the iPad and the Duo get their idiom and size classes by override.
    func window(_ screen: Screen) throws -> UIWindow {
        let layout = RootLayout(model: root, environment: environment)
        switch screen {
        case .phone:
            return try window(layout, size: screen.size, regular: false)
        case .duoInner:
            // A phone idiom on a non-foldable model id: the inner screen is the split root on a `.phone` (`.duoInner`).
            return try window(
                layout.environment(\.rootLayoutIdiom, .phone).environment(\.tabSplitIdiom, .phone)
                    .environment(\.rootLayoutModelIdentifier, "iPhone18,1"),
                size: screen.size, regular: true
            )
        case .pad:
            return try window(
                layout.environment(\.rootLayoutIdiom, .pad).environment(\.tabSplitIdiom, .pad), size: screen.size, regular: true
            )
        }
    }

    /// A window of `size` points showing `view`, dark; `regular` forces the regular size classes.
    private func window<Content: View>(_ view: Content, size: CGSize, regular: Bool) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let host = UIHostingController(rootView: themed(view))
        host.overrideUserInterfaceStyle = .dark
        if regular {
            host.traitOverrides.horizontalSizeClass = .regular
            host.traitOverrides.verticalSizeClass = .regular
        }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = host
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    /// Polls `condition` with a layout pass each time, for up to `seconds`.
    static func wait(_ window: UIWindow, seconds: Double = 40, until condition: () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(seconds)
        while clock.now < deadline {
            window.layoutIfNeeded()
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }

    /// Renders `window` at `scale` and writes `<name>.png` into the output folder; returns the image.
    @discardableResult
    static func shoot(_ window: UIWindow, name: String, scale: CGFloat) throws -> UIImage {
        window.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let folder = try #require(Self.folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try #require(image.pngData()).write(to: folder.appending(path: "\(name).png"))
        return image
    }

    /// Every `UICollectionView` below `view`.
    static func lists(in view: UIView) -> [UICollectionView] {
        ((view as? UICollectionView).map { [$0] } ?? []) + view.subviews.flatMap { lists(in: $0) }
    }
}
