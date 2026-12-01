import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The real roots in a window of one layout, « Composer moderne » on, a topic open and shown (#1568, #1569): topic 1 of Favoris,
/// or in Catégories the first topic of a forum list pushed over the forum list.
@MainActor
struct DuoComposerHost {
    let window: UIWindow
    let root: RootModel
    /// The tab whose topic is open: Favoris, or Catégories (Favoris' for a conversation of Messages).
    let navigation: NavigationModel
    let reader: TopicReaderModel
    let drafts: DraftStore
    let box: DuoFramesBox

    /// Where the topic is opened from.
    enum Tab: CaseIterable, Sendable {
        case favorites, categories, messages

        var rootTab: RootTab {
            switch self {
            case .favorites: .favorites
            case .categories: .categories
            case .messages: .messages
            }
        }
    }

    /// The roots in `layout`, a topic open, its page shown with its reply form; in Catégories when `categories`.
    static func open(layout: ReaderDuoDockedComposerHostedTests.Layout, categories: Bool = false) async throws -> DuoComposerHost {
        try await open(layout: layout, tab: categories ? .categories : .favorites)
    }

    /// The roots in `layout`, a topic of `tab` open (a conversation in Messages), its page shown with its reply form.
    static func open(layout: ReaderDuoDockedComposerHostedTests.Layout, tab: Tab) async throws -> DuoComposerHost {
        let categories = tab == .categories
        let data = FakeDataSource()
        data.favoritesHandler = { _ in FavoritesPage(sections: [favoriteSection(13, (1...3).map { favoriteTopic($0) })]) }
        let pages = FakeTopicPages { target in page(target.page) }
        let forums = ForumListModel(dataSource: data)
        let root = RootModel(
            forums: forums,
            categories: NavigationModel(dataSource: data, forums: forums, topicPages: pages),
            favorites: NavigationModel(dataSource: data, forums: forums, sessionIsLoggedIn: { true }, topicPages: pages,
                                       startupSource: .flagged),
            messages: MessageListModel(source: FakePrivateMessages(), isLoggedIn: { true }, topicPages: pages),
            store: InMemorySettingsStore(), initial: .tab(tab.rootTab)
        )
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let box = DuoFramesBox()
        let window = try hostedWindow(root: root, environment: environment(data: data, pages: pages, drafts: drafts), box: box,
                                      layout: layout)
        let navigation = categories ? root.categories : root.favorites
        let shownReader: @MainActor () -> TopicReaderModel?
        switch tab {
        case .categories:
            navigation.selectedSource = .forum(.forum(13), title: "Forum")
            navigation.selectedTopic = topicSummary(10) // the first topic of `topicPage(page: 1)`
            shownReader = { navigation.selectedTopic.flatMap(navigation.reader(for:)) }
        case .favorites:
            navigation.selectedTopic = favoriteTopic(1)
            shownReader = { navigation.selectedTopic.flatMap(navigation.reader(for:)) }
        case .messages:
            let thread = messageThread(4242)
            root.messages.selected = thread
            shownReader = { root.messages.selected.flatMap(root.messages.reader(for:)) }
        }
        let reader = try #require(await readerShown(shownReader, window: window), "the topic is shown with its reply form")
        return DuoComposerHost(window: window, root: root, navigation: navigation, reader: reader, drafts: drafts, box: box)
    }

    private static func hostedWindow(
        root: RootModel, environment: AppEnvironment, box: DuoFramesBox, layout: ReaderDuoDockedComposerHostedTests.Layout
    ) throws -> UIWindow {
        let settings = ExperimentalSettings(store: InMemorySettingsStore())
        settings.set(.modernComposer, isOn: true)
        var view = AnyView(RootLayout(model: root, environment: environment)
            .environment(settings)
            .environment(\.composerLayoutProbe, box.probe)
            .environment(makeModel(store: InMemoryCredentialStore())))
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        if !ReaderDuoDockedComposerHostedTests.isAFoldable || layout != .cover {
            // Not a foldable by its model: the side inset alone makes the window a cover screen (`PhoneDisplayPolicy`); the inner
            // screen is the split root on a `.phone` (`.duoInner`).
            view = AnyView(view.environment(\.rootLayoutIdiom, .phone).environment(\.tabSplitIdiom, .phone)
                .environment(\.rootLayoutModelIdentifier, "iPhone18,1"))
        }
        let controller = UIHostingController(rootView: view)
        window.rootViewController = controller
        shape(window, controller, as: layout)
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    /// The text card's frame once the composer is laid out and still (four equal reads in a row, #1194).
    func settledCard() async throws -> CGRect {
        var last: CGRect?
        var steady = 0
        await until(every: .milliseconds(50)) {
            window.layoutIfNeeded()
            let card = box.frames[.card]
            steady = card != nil && card == last ? steady + 1 : 0
            last = card
            return steady >= 4
        }
        return try #require(last, "the composer's card is never laid out: \(box.frames)")
    }

    private static func readerShown(_ current: @MainActor () -> TopicReaderModel?, window: UIWindow) async -> TopicReaderModel? {
        var shown: TopicReaderModel?
        await until(every: .milliseconds(50), timeout: .seconds(120)) {
            window.layoutIfNeeded()
            guard let reader = current(), reader.hasShownDocument, reader.replyTarget != nil else { return false }
            shown = reader
            return true
        }
        return shown
    }

    nonisolated private static func page(_ number: Int) -> ReaderPage {
        let messages = (0..<3).map { index in
            ReaderMessage(
                numreponse: number * 100 + index, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil,
                content: MessageContent(html: "<div style=\"height:900px\">m\(index)</div>")
            )
        }
        var page = ReaderPage(topicID: readerTopic, title: "Sujet p\(number)", currentPage: number, maxPage: 3, messages: messages)
        page.answerURL = replyFormURL
        return page
    }

    static func readerServices() -> ReaderServices {
        ReaderServices(
            imageFetcher: ReaderImageFetcher(transport: MockTransport(replies: [])),
            settings: ReaderSettings(
                autoLoadsThirdPartyImages: { false }, renderOptions: { ReaderRenderOptions() }, swipesPages: { false }
            ),
            profiles: FakeUserProfiles([])
        )
    }

    private static func environment(data: FakeDataSource, pages: FakeTopicPages, drafts: DraftStore) -> AppEnvironment {
        AppEnvironment(
            session: HFRSession(), dataSource: data, visibility: ForumVisibility(), currentAccountName: nil, topicPages: pages,
            reader: readerServices(), privateMessages: FakePrivateMessages(),
            // One reply confirmed: the tests that send it see the composer close.
            composer: ComposerFixture.services(poster: ScriptedPoster([.success(replyConfirmed)]), drafts: drafts),
            filteredPosts: .unavailable,
            favoriteStores: FavoritesStores(
                layout: FavoritesLayoutStore(persistence: InMemorySmallStorePersistence()),
                superFavorites: SuperFavoritesStore(persistence: InMemorySmallStorePersistence()), account: nil
            ),
            flagActions: nil, memberAvatars: nil,
            pseudoListsSnapshot: PseudoListsSnapshot(store: PseudoListStore(persistence: InMemoryPseudoListPersistence()), account: nil),
            blocklistChanges: nil, privateMessageCount: nil
        )
    }

    /// The window's size and size classes for `layout` (LOT-147's measured windows); on the Duo simulator the cover is its own
    /// screen, left as it is.
    private static func shape(_ window: UIWindow, _ controller: UIViewController, as layout: ReaderDuoDockedComposerHostedTests.Layout) {
        let (size, horizontal): (CGSize, UIUserInterfaceSizeClass) = switch layout {
        case .cover: (CGSize(width: 466, height: 678), .compact)
        case .innerLandscape: (CGSize(width: 890, height: 626), .regular)
        case .innerPortrait: (CGSize(width: 1004, height: 1427), .regular)
        case .regularIPhone: (CGSize(width: 402, height: 874), .compact)
        }
        if layout == .cover, ReaderDuoDockedComposerHostedTests.isAFoldable { return }
        window.frame = CGRect(origin: .zero, size: size)
        // The cover's column as a side inset (`CoverScreenThumbActionsTests`).
        if layout == .cover { controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 44) }
        controller.traitOverrides.horizontalSizeClass = horizontal
        controller.traitOverrides.verticalSizeClass = .regular
    }
}

extension DuoComposerHost {
    /// The bottom of the window's safe area, in window coordinates: where the keyboard's top edge would be.
    static func safeBottom(of window: UIWindow) -> CGFloat {
        guard let view = window.rootViewController?.view else { return window.bounds.maxY }
        return view.convert(view.safeAreaLayoutGuide.layoutFrame, to: window).maxY
    }

    /// The controllers presented over the roots (a sheet, a cover, an alert), by class.
    static func presented(in window: UIWindow) -> [String] {
        controllers(in: window).compactMap(\.presentedViewController).map { "\(type(of: $0))" }
    }

    static func split(in window: UIWindow) -> UISplitViewController? {
        controllers(in: window).lazy.compactMap { $0 as? UISplitViewController }.first
    }

    /// What the split shows: its display mode and whether its list columns are on screen.
    static func columns(_ split: UISplitViewController) -> String {
        let shown = [UISplitViewController.Column.primary, .supplementary].map { column in
            split.viewController(for: column)?.viewIfLoaded?.window != nil && !split.isCollapsed
        }
        return "mode \(split.displayMode.rawValue) primary \(shown[0]) supplementary \(shown[1])"
    }

    static func controllers(in window: UIWindow) -> [UIViewController] {
        var result: [UIViewController] = []
        var queue: [UIViewController] = window.rootViewController.map { [$0] } ?? []
        while !queue.isEmpty {
            let controller = queue.removeFirst()
            if controller.viewIfLoaded?.window != nil { result.append(controller) }
            queue.append(contentsOf: controller.children)
            if let presented = controller.presentedViewController, !result.contains(presented) { queue.append(presented) }
        }
        return result
    }

    static func views(in view: UIView) -> [UIView] { [view] + view.subviews.flatMap { views(in: $0) } }

    /// The centre of the first list row (a collection or table cell) of `column`, in window coordinates.
    func rowCentre(of column: UISplitViewController.Column) -> CGPoint? {
        guard let split = Self.split(in: window), let view = split.viewController(for: column)?.viewIfLoaded,
              view.window != nil else { return nil }
        let cells = Self.views(in: view).filter { ($0 is UICollectionViewCell || $0 is UITableViewCell) && !$0.isHidden }
            .map { $0.convert($0.bounds, to: window) }
            .filter { $0.height > 20 && window.bounds.contains(CGPoint(x: $0.midX, y: $0.midY)) }
        return cells.min { $0.minY < $1.minY }.map { CGPoint(x: $0.midX, y: $0.midY) }
    }

    /// Whether a touch at `point` reaches a list (a collection or table view, a cell) or a navigation bar's control: not the shield.
    func touchReachesTheColumn(at point: CGPoint) -> Bool {
        guard let hit = window.hitTest(point, with: nil) else { return false }
        return sequence(first: hit, next: \.superview).contains { view in
            view is UICollectionView || view is UITableView || (view is UIControl && view.superview.map(Self.isInBar) == true)
        }
    }

    private static func isInBar(_ view: UIView) -> Bool {
        sequence(first: view, next: \.superview).contains { $0 is UINavigationBar }
    }

    /// The navigation controller of `column`'s stack whose top screen was pushed, if any.
    func pushedStack(in column: UISplitViewController.Column) -> UINavigationController? {
        guard let split = Self.split(in: window), let columnController = split.viewController(for: column) else { return nil }
        var queue: [UIViewController] = [columnController]
        while !queue.isEmpty {
            let controller = queue.removeFirst()
            if let stack = controller as? UINavigationController, stack.viewControllers.count > 1 { return stack }
            queue.append(contentsOf: controller.children)
        }
        return nil
    }
}

/// The composer's parts as laid out (`ComposerLayoutProbe`), in window coordinates.
@MainActor
final class DuoFramesBox {
    var frames: [ComposerLayoutProbe.Part: CGRect] = [:]
    var layout = ComposerCardLayout()

    var probe: ComposerLayoutProbe {
        ComposerLayoutProbe(frame: { [weak self] part, frame in self?.frames[part] = frame }, layout: { [weak self] in self?.layout = $0 })
    }
}
