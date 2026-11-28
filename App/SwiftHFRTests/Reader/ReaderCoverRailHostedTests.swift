import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit
import WebKit

/// Issues #1419 and #1418 on the iPhone Duo cover screen, where iOS lays the bar items in its column on the right edge: the real
/// roots (`RootLayout`) with a topic open. Before the fix the end's "N / M" went to a bottom bar of its own, which moved the
/// page's bottom edge, which the end of the page is measured against: the end went off screen, the bar went, the end came back,
/// every 50 to 100 ms (iOS 27.2 Duo simulator: 79 changes in 8 s), with ghost pills at the bottom, an empty column and a second
/// « Actualiser » in it. A first fix that kept the page at its end still blinked on a page whose end fell inside the strip,
/// and when a scroll stopped 2.33 points short of the end (review of #1479). On the Duo simulator the window is its own screen
/// (the system's column is real); elsewhere a cover window is emulated as `CoverScreenThumbActionsTests` does (466 × 678 pt, the
/// strip as a side inset), which checks the items but cannot show the system's column.
@MainActor
@Suite(.serialized)
struct ReaderCoverRailHostedTests: ReaderWebTesting {
    nonisolated private static var isAFoldable: Bool { PhoneDisplayPolicy.isFoldableModel(PhoneDisplayPolicy.currentModelIdentifier) }

    /// What the bars hold at one moment: the bottom-bar items' titles (spacers as "·"), the top trailing items' titles, the page's
    /// bottom inset, where it is scrolled, and whether the "N / M" pill is drawn at the bottom.
    struct Bars: Equatable, CustomStringConvertible {
        var bottom: [String] = []
        var topTrailing: [String] = []
        var insetBottom: CGFloat = 0
        var offset: CGFloat = 0
        /// The controls drawn where the "N / M" pill goes (`bubbles(in:)`): class and frame, for the failure messages.
        var bubbles: [String] = []
        var showsBubble: Bool { !bubbles.isEmpty }
        var description: String { "bottom \(bottom), top \(topTrailing), inset \(insetBottom), offset \(offset), bubble \(bubbles)" }
    }

    /// How the page is brought to (or near) its end, the cases the review of #1479 found blinking.
    enum Move: CaseIterable, Sendable {
        /// A tall page scrolled to its end.
        case toTheEnd
        /// A tall page stopped 2.33 points short of its end (the page's own rounding calls it the end).
        case justShortOfTheEnd
        /// At the end, then 10 points back up.
        case upFromTheEnd
        /// A one-message page, never scrolled, whose end falls inside the first fix's strip (42 points): it blinked at rest there.
        /// Under a strip of one height its end is under the strip until a scroll: not at its end, and still.
        case shortPage
    }

    /// Each move, then three seconds of layout passes: the page's bottom inset and the column's items never change from what
    /// they were before the move (the strip keeps its height, the column its items: no second « Actualiser », the bubble not
    /// among them), the pill shows at the end and not 10 points above it, and nothing moves the page. Red at a03e0481 (the
    /// first fix: its strip came with the end) and at dev-swift (the bubble and the refresh went in and out of the column).
    @Test(arguments: Move.allCases)
    func theColumnAndThePageStayStillAtTheEnd(move: Move) async throws {
        let heights = move == .shortPage ? try await shortPageHeights() : [900, 900, 900]
        let (window, web) = try await open(heights: heights)
        defer { window.isHidden = true }
        let scrollView = web.scrollView
        func end() -> CGFloat { scrollView.contentSize.height + scrollView.contentInset.bottom - scrollView.bounds.height }
        let before = Self.bars(in: window, web: web)
        // The scroll view itself moves, as a finger that stops there (a page script would scroll to the end of whatever bars
        // WebKit knows when it runs, which hid the loop once).
        switch move {
        case .toTheEnd: scrollView.setContentOffset(CGPoint(x: 0, y: end()), animated: false)
        case .justShortOfTheEnd: scrollView.setContentOffset(CGPoint(x: 0, y: end() - 7.0 / 3), animated: false)
        case .upFromTheEnd:
            scrollView.setContentOffset(CGPoint(x: 0, y: end()), animated: false)
            _ = try await Self.sample(window, web, for: .seconds(2))
            scrollView.setContentOffset(CGPoint(x: 0, y: end() - 10), animated: false)
        case .shortPage: break
        }
        let target = scrollView.contentOffset.y
        let seen = try await Self.sample(window, web, for: .seconds(3))
        let last = seen[seen.count - 1]
        print("ReaderCoverRailHostedTests \(move): before \(before); then \(seen)")
        #expect(seen.allSatisfy { $0.insetBottom == before.insetBottom }, "\(move): the bottom inset changed: \(before) then \(seen)")
        #expect(seen.allSatisfy { $0.bottom == before.bottom }, "\(move): the column's items changed: \(before) then \(seen)")
        #expect(seen.allSatisfy { $0.offset == target }, "\(move): the page moved from \(target): \(seen)")
        #expect(!last.bottom.contains("Actualiser") && last.topTrailing.filter { $0 == "Actualiser" }.count == 1, "\(last)")
        #expect(!last.bottom.contains { $0.contains(" / ") }, "the page bubble is not a column item: \(last)")
        switch move {
        case .toTheEnd: #expect(last.showsBubble, "\(move): no pill at the end: \(last)")
        case .upFromTheEnd: #expect(!last.showsBubble, "\(move): the pill stayed 10 points above the end: \(last)")
        // The end or not by the page's own rounding; a short page under its strip: either way still, as checked above.
        case .justShortOfTheEnd, .shortPage: break
        }
    }
}

extension ReaderCoverRailHostedTests {
    /// One message whose page ends 20 points inside the bubble strip's 42 (the strip of the first fix): measured on a first page of
    /// one 900-point message (the page's own chrome around it), against the window's bottom safe area without any strip.
    private func shortPageHeights() async throws -> [Int] {
        let (window, web) = try await open(heights: [900])
        defer { window.isHidden = true }
        let scrollView = web.scrollView
        let chrome = scrollView.contentSize.height - 900
        let visible = scrollView.bounds.height - scrollView.contentInset.top - window.safeAreaInsets.bottom
        return [Int(visible - chrome - 20)]
    }

    /// The roots in a cover-screen window with topic 1 (page 1 of 3, one message per height) open from Favoris, once its page is
    /// shown and the column holds its items.
    private func open(heights: [Int]) async throws -> (UIWindow, WKWebView) {
        let window = try host(heights: heights)
        #expect(await until({ Self.views(in: window).contains { $0 is WKWebView } }, timeout: .seconds(30)))
        let web = try #require(Self.views(in: window).compactMap { $0 as? WKWebView }.first)
        let total = CGFloat(heights.reduce(0, +))
        let ready = await until({
            window.layoutIfNeeded()
            return web.scrollView.contentSize.height > total && Self.bars(in: window, web: web).bottom.contains("Répondre")
        }, timeout: .seconds(60))
        #expect(ready, "\(web.scrollView.contentSize), \(Self.bars(in: window, web: web))")
        return (window, web)
    }

    nonisolated private static func page(_ number: Int, heights: [Int]) -> ReaderPage {
        func message(_ index: Int) -> ReaderMessage {
            ReaderMessage(
                numreponse: number * 100 + index, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil,
                content: MessageContent(html: "<div style=\"height:\(heights[index])px\">m\(index)</div>")
            )
        }
        var page = ReaderPage(
            topicID: readerTopic, title: "Sujet p\(number)", currentPage: number, maxPage: 3, messages: heights.indices.map(message)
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

    private func host(heights: [Int]) throws -> UIWindow {
        let data = FakeDataSource()
        data.favoritesHandler = { _ in FavoritesPage(sections: [favoriteSection(13, (1...3).map { favoriteTopic($0) })]) }
        let pages = FakeTopicPages { target in Self.page(target.page, heights: heights) }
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

    /// The "N / M" pill on screen: a control centred under the page (the column and its spacers leave the middle free), in the
    /// window's lower 170 points, outside a tab bar (the emulated window's root keeps one in its hierarchy). The bubble's `Menu`
    /// is drawn by a UIKit control (`HostingUIButton` on iOS 27.2); the column's buttons are on the right edge.
    private static func bubbles(in window: UIWindow) -> [String] {
        let content = window.rootViewController?.view.safeAreaLayoutGuide.layoutFrame ?? window.bounds
        return views(in: window).compactMap { view in
            guard view is UIControl, view.window != nil, !view.isHidden, view.alpha > 0.01,
                  !sequence(first: view, next: \.superview).contains(where: { $0 is UITabBar }) else { return nil }
            let frame = view.convert(view.bounds, to: window)
            guard abs(frame.midX - content.midX) < 40, frame.minY > window.bounds.height - 170, frame.width < 160 else { return nil }
            return "\(type(of: view))@\(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height))"
        }
    }

    private static func bars(in window: UIWindow, web: WKWebView) -> Bars {
        func title(_ item: UIBarButtonItem) -> String { item.title ?? item.accessibilityLabel ?? "·" }
        var bars = Bars(insetBottom: web.obscuredContentInsets.bottom, offset: web.scrollView.contentOffset.y)
        for controller in controllers(in: window) {
            bars.bottom += (controller.toolbarItems ?? []).map(title)
            bars.topTrailing += (controller.navigationItem.rightBarButtonItems ?? []).map(title)
            bars.topTrailing += controller.navigationItem.trailingItemGroups.flatMap(\.barButtonItems).map(title)
        }
        bars.bubbles = bubbles(in: window)
        return bars
    }

    /// Every distinct state of the bars over `duration`, read every 25 ms after a layout pass: a "nothing changes" watch.
    private static func sample(_ window: UIWindow, _ web: WKWebView, for duration: Duration) async throws -> [Bars] {
        var seen: [Bars] = [bars(in: window, web: web)]
        let clock = ContinuousClock()
        let start = clock.now
        while clock.now - start < duration {
            try await Task.sleep(for: .milliseconds(25))
            window.layoutIfNeeded()
            let now = bars(in: window, web: web)
            if now != seen.last { seen.append(now) }
        }
        return seen
    }
}
