import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit
import WebKit

/// Issues #1568 and #1569: the reader's reply composer with « Composer moderne » on, in the real roots (`RootLayout`) with a
/// topic open from Favoris. On the iPhone Duo cover screen the page strip that keeps its height beside the system's column
/// (#1419) stayed under the docked bar, between it and the keyboard (#1569); on the inner screen in landscape (regular width)
/// the composer was a sheet: a card, the page behind it inert, the list column brought back (#1568). The window's bottom safe
/// area stands for the keyboard's top edge: the docked bar rides on both the same way (`safeAreaInset`).
@MainActor
@Suite(.serialized)
struct ReaderDuoDockedComposerHostedTests: ReaderWebTesting {
    nonisolated static var isAFoldable: Bool { PhoneDisplayPolicy.isFoldableModel(PhoneDisplayPolicy.currentModelIdentifier) }

    /// Where the reader is (the windows of `ReaderCoverRailHostedTests`).
    enum Layout: CaseIterable, Sendable {
        /// The cover screen: compact width, the tab bar root, the bars in the system's column on the right edge.
        case cover
        /// The inner screen in landscape: 890 × 626, regular in both dimensions, the split with the Favoris list beside the reader.
        case innerLandscape
        /// A regular iPhone in portrait (402 × 874, compact width): only off a foldable.
        case regularIPhone
    }

    /// Opening the reply docks the bar on the keyboard in every layout: no sheet, nothing between the bar and the keyboard (the
    /// gap under the text card is the chrome's own, as on an iPhone), and the split's columns left as they were.
    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone), arguments: Layout.allCases)
    func theReplyIsDockedOnTheKeyboard(layout: Layout) async throws {
        guard layout != .regularIPhone || !Self.isAFoldable else { return }
        let hosted = try await DuoComposerHost.open(layout: layout)
        defer { hosted.window.isHidden = true }
        let window = hosted.window
        let split = DuoComposerHost.split(in: window)
        if let split {
            // The operator's state (#1568): the list column closed, the topic alone. Opening the composer must leave it closed.
            split.hide(.supplementary)
            split.hide(.primary)
            _ = await until({ window.layoutIfNeeded(); return !DuoComposerHost.columns(split).contains("true") }, timeout: .seconds(5))
        }
        let columnsBefore = split.map { DuoComposerHost.columns($0) }
        await hosted.reader.requestReply()
        let card = try await hosted.settledCard()
        let presented = DuoComposerHost.presented(in: window)
        let safeBottom = DuoComposerHost.safeBottom(of: window)
        let gap = safeBottom - (card.maxY + ComposerChrome.docked.cardInsets.bottom)
        let columnsAfter = split.map { DuoComposerHost.columns($0) }
        print("[1568] \(layout): card \(card), safe bottom \(safeBottom), gap \(gap), presented \(presented), "
            + "columns \(String(describing: columnsBefore)) -> \(String(describing: columnsAfter)), window \(window.frame)")
        #expect(presented.isEmpty, "\(layout): the composer is presented as \(presented), not docked")
        #expect(abs(gap) < 1, "\(layout): \(gap) pt between the bar and the keyboard (card \(card), safe bottom \(safeBottom))")
        #expect(columnsAfter == columnsBefore, "\(layout): the split's columns changed: \(String(describing: columnsAfter))")
    }

    /// #1568: with a draft in the docked composer, the list column beside it is shielded: a tap there asks the ✕'s question
    /// (« Garder ce texte ? ») and the topic on screen stays, with its composer (`DockedComposerLeaveGuard`).
    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone))
    func aTapInTheListWithADraftAsksAndKeepsTheTopic() async throws {
        let hosted = try await DuoComposerHost.open(layout: .innerLandscape)
        defer { hosted.window.isHidden = true }
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let target = try #require(hosted.reader.replyTarget)
        try await hosted.drafts.save("Un brouillon en cours.", for: target.draftContext, account: ComposerFixture.account)
        await hosted.reader.requestReply()
        _ = try await hosted.settledCard()
        let shields = { HostedAccessibility.elements(under: hosted.window).filter { $0.accessibilityLabel == "Réponse en cours" } }
        try #require(await until { !shields().isEmpty }, "the list and sidebar columns are shielded")
        let topic = hosted.root.favorites.selectedTopic
        let shield = try #require(shields().first)
        #expect(shield.accessibilityActivate())
        let asked = await until {
            DuoComposerHost.controllers(in: hosted.window).contains { ($0 as? UIAlertController)?.title == "Garder ce texte ?" }
        }
        #expect(asked, "the composer's close question: \(DuoComposerHost.presented(in: hosted.window))")
        #expect(hosted.root.favorites.selectedTopic == topic, "the topic on screen did not change")
        #expect(hosted.reader.suspendsPageInteractions, "its composer is still open")
    }
}

/// The real roots in a window of one layout, « Composer moderne » on, topic 1 of Favoris open and shown.
@MainActor
struct DuoComposerHost {
    let window: UIWindow
    let root: RootModel
    let reader: TopicReaderModel
    let drafts: DraftStore
    let box: DuoFramesBox

    /// The roots in `layout`, topic 1 open, its page shown with its reply form.
    static func open(layout: ReaderDuoDockedComposerHostedTests.Layout) async throws -> DuoComposerHost {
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
            store: InMemorySettingsStore(), initial: .tab(.favorites)
        )
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let settings = ExperimentalSettings(store: InMemorySettingsStore())
        settings.set(.modernComposer, isOn: true)
        let box = DuoFramesBox()
        var view = AnyView(RootLayout(model: root, environment: environment(data: data, pages: pages, drafts: drafts))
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
        root.favorites.selectedTopic = favoriteTopic(1)
        let reader = try #require(await readerShown(root: root, window: window), "topic 1 is shown with its reply form")
        return DuoComposerHost(window: window, root: root, reader: reader, drafts: drafts, box: box)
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

    private static func readerShown(root: RootModel, window: UIWindow) async -> TopicReaderModel? {
        var shown: TopicReaderModel?
        await until(every: .milliseconds(50), timeout: .seconds(120)) {
            window.layoutIfNeeded()
            guard let topic = root.favorites.selectedTopic, let reader = root.favorites.reader(for: topic),
                  reader.hasShownDocument, reader.replyTarget != nil else { return false }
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

    private static func environment(data: FakeDataSource, pages: FakeTopicPages, drafts: DraftStore) -> AppEnvironment {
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
            composer: ComposerFixture.services(poster: ScriptedPoster([]), drafts: drafts), filteredPosts: .unavailable,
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
        case .regularIPhone: (CGSize(width: 402, height: 874), .compact)
        }
        if layout == .cover, ReaderDuoDockedComposerHostedTests.isAFoldable { return }
        window.frame = CGRect(origin: .zero, size: size)
        // The cover's column as a side inset (`CoverScreenThumbActionsTests`).
        if layout == .cover { controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 44) }
        controller.traitOverrides.horizontalSizeClass = horizontal
        controller.traitOverrides.verticalSizeClass = .regular
    }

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
