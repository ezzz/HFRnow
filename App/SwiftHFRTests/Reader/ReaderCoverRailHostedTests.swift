import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit
import WebKit

/// Issues #1419 and #1418 on the iPhone Duo cover screen, where iOS lays the bar items in its column on the right edge: the real
/// roots (`RootLayout`) with a topic open on a tall page, scrolled to its end. Before the fix the end's "N / M" went to a bottom
/// bar of its own, 24 points that moved the end off screen, which took the bar away, which brought the end back: the items,
/// the bottom inset and the controls changed every 50 to 100 ms (measured on the iOS 27.2 Duo simulator, 79 changes in 8 s),
/// with ghost pills at the bottom and an empty rail, and the rail carried a second « Actualiser ». On the Duo simulator the
/// window is its own screen (the system's column is real); elsewhere a cover window is emulated as `CoverScreenThumbActionsTests`
/// does (466 × 678 pt, the strip as a side inset), which checks the items but cannot show the system's column.
@MainActor
@Suite(.serialized)
struct ReaderCoverRailHostedTests: ReaderWebTesting {
    nonisolated private static var isAFoldable: Bool { PhoneDisplayPolicy.isFoldableModel(PhoneDisplayPolicy.currentModelIdentifier) }

    /// What the bars hold at one moment: the bottom-bar items' titles (spacers as "·"), the top trailing items' titles, the page's
    /// bottom inset and where it is scrolled.
    private struct Bars: Equatable, CustomStringConvertible {
        var bottom: [String] = []
        var topTrailing: [String] = []
        var insetBottom: CGFloat = 0
        var offset: CGFloat = 0
        var description: String { "bottom \(bottom), top \(topTrailing), inset \(insetBottom), offset \(offset)" }
    }

    nonisolated private static func tallPage(_ number: Int) -> ReaderPage {
        func message(_ index: Int) -> ReaderMessage {
            ReaderMessage(
                numreponse: number * 100 + index, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil,
                content: MessageContent(html: "<div style=\"height:900px\">m\(index)</div>")
            )
        }
        var page = ReaderPage(
            topicID: readerTopic, title: "Sujet p\(number)", currentPage: number, maxPage: 3, messages: (0..<3).map(message)
        )
        page.answerURL = replyFormURL
        return page
    }

    private static func environment(data: FakeDataSource, pages: FakeTopicPages) -> AppEnvironment {
        let services = ReaderServices(
            imageFetcher: ReaderImageFetcher(transport: MockTransport(replies: [])),
            settings: ReaderSettings(
                autoLoadsThirdPartyImages: { false }, renderOptions: { ReaderRenderOptions() }, swipesPages: { false }
            ),
            profiles: FakeUserProfiles([])
        )
        return AppEnvironment(
            session: HFRSession(), dataSource: data, visibility: ForumVisibility(), currentAccountName: nil, topicPages: pages,
            reader: services, privateMessages: FakePrivateMessages(),
            composer: ComposerFixture.services(poster: ScriptedPoster([])), filteredPosts: .unavailable,
            favoriteStores: FavoritesStores(
                layout: FavoritesLayoutStore(persistence: InMemorySmallStorePersistence()),
                superFavorites: SuperFavoritesStore(persistence: InMemorySmallStorePersistence()), account: nil
            ),
            flagActions: nil, memberAvatars: nil,
            pseudoListsSnapshot: PseudoListsSnapshot(store: PseudoListStore(persistence: InMemoryPseudoListPersistence()), account: nil),
            blocklistChanges: nil, privateMessageCount: nil
        )
    }

    /// The roots in a cover-screen window with topic 1 (page 1 of 3) open from Favoris.
    private func host() throws -> UIWindow {
        let data = FakeDataSource()
        data.favoritesHandler = { _ in FavoritesPage(sections: [favoriteSection(13, (1...3).map { favoriteTopic($0) })]) }
        let pages = FakeTopicPages { target in Self.tallPage(target.page) }
        let forums = ForumListModel(dataSource: data)
        let root = RootModel(
            forums: forums,
            categories: NavigationModel(dataSource: data, forums: forums, topicPages: pages),
            favorites: NavigationModel(dataSource: data, forums: forums, sessionIsLoggedIn: { true }, topicPages: pages,
                                       startupSource: .flagged),
            messages: MessageListModel(source: FakePrivateMessages(), isLoggedIn: { true }, topicPages: pages),
            store: InMemorySettingsStore(), initial: .tab(.favorites)
        )
        var view = AnyView(RootLayout(model: root, environment: Self.environment(data: data, pages: pages))
            .environment(makeModel(store: InMemoryCredentialStore())))
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        if !Self.isAFoldable {
            // Not a foldable by its model: the side inset alone makes the window a cover screen (`PhoneDisplayPolicy`).
            view = AnyView(view.environment(\.rootLayoutIdiom, .phone).environment(\.tabSplitIdiom, .phone)
                .environment(\.rootLayoutModelIdentifier, "iPhone18,1"))
        }
        let controller = UIHostingController(rootView: view)
        window.rootViewController = controller
        if !Self.isAFoldable {
            window.frame = CGRect(x: 0, y: 0, width: 466, height: 678)
            controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 44)
            controller.traitOverrides.horizontalSizeClass = .compact
            controller.traitOverrides.verticalSizeClass = .regular
        }
        window.isHidden = false
        window.layoutIfNeeded()
        root.favorites.selectedTopic = favoriteTopic(1)
        return window
    }

    private static func views(in view: UIView) -> [UIView] { [view] + view.subviews.flatMap { views(in: $0) } }

    private static func controllers(in window: UIWindow) -> [UIViewController] {
        var result: [UIViewController] = []
        var queue: [UIViewController] = window.rootViewController.map { [$0] } ?? []
        while !queue.isEmpty {
            let controller = queue.removeFirst()
            if controller.viewIfLoaded?.window != nil { result.append(controller) }
            queue.append(contentsOf: controller.children)
            if let presented = controller.presentedViewController { queue.append(presented) }
        }
        return result
    }

    private static func bars(in window: UIWindow, web: WKWebView) -> Bars {
        func title(_ item: UIBarButtonItem) -> String { item.title ?? item.accessibilityLabel ?? "·" }
        var bars = Bars(insetBottom: web.obscuredContentInsets.bottom, offset: web.scrollView.contentOffset.y)
        for controller in controllers(in: window) {
            bars.bottom += (controller.toolbarItems ?? []).map(title)
            bars.topTrailing += (controller.navigationItem.rightBarButtonItems ?? []).map(title)
            bars.topTrailing += controller.navigationItem.trailingItemGroups.flatMap(\.barButtonItems).map(title)
        }
        return bars
    }

    /// The end of the page on screen: the scroll view at its last offset under the bars it has now.
    private static func isAtEnd(_ web: WKWebView) -> Bool {
        let scrollView = web.scrollView
        return ReaderScrollGeometry.pastEnd(
            offsetY: scrollView.contentOffset.y, viewportHeight: scrollView.bounds.height,
            contentHeight: scrollView.contentSize.height, insetTop: scrollView.contentInset.top,
            insetBottom: scrollView.contentInset.bottom
        ) >= -2
    }

    /// Scrolled once to the end of a tall page and watched for three seconds of layout passes from that moment: the rail's items
    /// stay those of the middle of the page (no second « Actualiser », the page bubble not among them), the bubble's bottom strip
    /// comes once and stays, and the page stays at its end. Red before the fix: the items and the inset alternated about ten
    /// times a second.
    @Test func atTheEndOfAPageTheRailStaysPutAndHoldsOneRefresh() async throws {
        let window = try host()
        defer { window.isHidden = true }
        #expect(await until({ Self.views(in: window).contains { $0 is WKWebView } }, timeout: .seconds(30)))
        let web = try #require(Self.views(in: window).compactMap { $0 as? WKWebView }.first)
        #expect(await until({ web.scrollView.contentSize.height > 2000 }, timeout: .seconds(60)), "\(web.scrollView.contentSize)")
        try await Task.sleep(for: .seconds(1))
        let middle = Self.bars(in: window, web: web)
        // One scroll of the scroll view to its end, as a finger that stops there (a page script would scroll to the end of
        // whatever bars WebKit knows when it runs): nothing scrolls the page afterwards. Watched from that moment.
        let scrollView = web.scrollView
        let end = scrollView.contentSize.height + scrollView.contentInset.bottom - scrollView.bounds.height
        scrollView.setContentOffset(CGPoint(x: 0, y: end), animated: false)
        var seen: [Bars] = [Self.bars(in: window, web: web)]
        let clock = ContinuousClock()
        let start = clock.now
        while clock.now - start < .seconds(3) {
            try await Task.sleep(for: .milliseconds(25))
            window.layoutIfNeeded()
            let now = Self.bars(in: window, web: web)
            if now != seen.last { seen.append(now) }
        }
        let settled = seen[seen.count - 1]
        print("ReaderCoverRailHostedTests middle: \(middle); from the scroll on: \(seen)")
        // The bubble's strip comes once and stays: the page's bottom inset grows at most once, never back (no blinking), and the
        // rail's items never change on the way.
        let insets = seen.map(\.insetBottom).reduce(into: [CGFloat]()) { if $0.last != $1 { $0.append($1) } }
        #expect(insets.count <= 2, "the bottom inset changed \(insets.count - 1) times at the end of the page: \(insets); \(seen)")
        #expect(seen.allSatisfy { $0.bottom == middle.bottom }, "the rail's items changed: \(middle) then \(seen)")
        #expect(Self.isAtEnd(web), "the page left its end: \(Self.bars(in: window, web: web))")
        #expect(!settled.bottom.contains("Actualiser") && settled.topTrailing.filter { $0 == "Actualiser" }.count == 1, "\(settled)")
        #expect(!settled.bottom.contains { $0.contains(" / ") }, "the page bubble is not a rail item: \(settled)")
        // The bubble is at the bottom: a strip of its own under the page, which moved the page's bottom inset up.
        #expect(settled.insetBottom > middle.insetBottom, "no bottom strip for the bubble: \(middle) then \(settled)")
    }
}
