import Foundation
import HFRModels
import HFRParsing
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #870: every row of the page the list built reached `TopicRowView`, and the page's first row is one of them. Since #1510 the
/// list builds the rows it shows, no longer every loaded row, so the rows below the screen are not built.
/// `listBaseline` is `TopicListView.renders` of `model` taken when the model was made, before its list was shown.
@MainActor
func expectRowsDrawnThroughTopicRowView(
    _ topics: [TopicSummary], model: TopicListModel, listBaseline: [TopicListView.RenderPart: Int], rowBaseline: [String: Int],
    sourceLocation: SourceLocation = #_sourceLocation
) {
    let renders = TopicListView.renders[ObjectIdentifier(model)] ?? [:]
    let built = topics.filter { (renders[.row($0.id)] ?? 0) > (listBaseline[.row($0.id)] ?? 0) }
    if let first = topics.first {
        #expect(built.contains(first), "the list did not build the page's first row \(first.id)", sourceLocation: sourceLocation)
    }
    for topic in built {
        #expect(
            (TopicRowView.builds[topic.id] ?? 0) > (rowBaseline[topic.id] ?? 0), "no TopicRowView build for \(topic.id)",
            sourceLocation: sourceLocation
        )
    }
}

/// A topic list of one forum on a filter, hosted as a window.
struct HostedFilteredList {
    let window: UIWindow
    let model: TopicListModel
    let page: TopicListPage
    /// `TopicListView.renders` of `model` when it was made, before its list was shown.
    let listBaseline: [TopicListView.RenderPart: Int]
}

/// What each filter shows comes from a captured page (anonymized fixtures of `HFRParsingTests`), parsed by the engine's parser.
enum FilterCapture: CaseIterable {
    case all, favorites, tracked, read

    var flag: TopicListFlag {
        switch self {
        case .all: .all
        case .favorites: .favorites
        case .tracked: .tracked
        case .read: .read
        }
    }

    /// The capture of the forum's list on this filter, with rows on all four: Favoris and Suivis as the app sends them
    /// (`R1233a`, `R1233b`, #1233). The empty answers `R08-1` and `R08-3` are not hosted here: the empty state is not a filter
    /// difference.
    var capture: String {
        switch self {
        case .all: "R04-list-cat13-p1-anon"
        case .favorites: "R1233a-list-cat13-favoris-app-url"
        case .tracked: "R1233b-list-cat13-suivis-app-url"
        case .read: "R08-2-list-cat13-owntopic2"
        }
    }

    var pageURL: String {
        "/forum1.php?config=hfr.inc&cat=13&page=1&subcat=" + (flag == .all ? "" : "&owntopic=\(flag.filter.rawValue)")
    }

    func page(file: String = #filePath) throws -> TopicListPage {
        var root = URL(filePath: file)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        let url = root.appending(path: "Packages/HFRKit/Tests/HFRParsingTests/Fixtures/captures/\(capture).html")
        let html = try #require(String(bytes: Data(contentsOf: url), encoding: .utf8))
        return try TopicListParser.parse(html, pageURL: pageURL)
    }
}

/// #870: the four filters of a forum's list (Tous, Favoris, Suivis, Lus) draw through one list and one row component; they differ
/// only by what legacy's `topicHasFlag` gates (`MainWindow.swift:513-518` @ 87fe0d1c). This is the iPhone route: the
/// `TopicsColumn` that `RootTabsView` builds for the selected source, and the list its `openedCategory` push shows (the iPad
/// sidebar is `TopicFilterSidebarHostedTests`).
@MainActor
@Suite(.serialized)
struct TopicFilterListHostedTests {
    static func host(
        _ filter: FilterCapture, width: CGFloat = 402, style: UIUserInterfaceStyle = .light, pushed: Bool = false
    ) async throws -> HostedFilteredList {
        let page = try filter.page()
        let data = FakeDataSource()
        // Another forum (the pushed route's root) shows nothing, so rows of forum 13 can only come from the pushed list.
        let empty = TopicListPage(
            topics: [], navigation: PageNavigation(current: 1, last: 1, nextPath: nil, previousPath: nil)
        )
        data.topicHandler = { category, _ in category == .forum(13) ? page : empty }
        let topicFilter = TopicFilterModel(settings: InMemorySettingsStore())
        topicFilter.flag = filter.flag
        let source = TopicSource.forum(.forum(13), title: "Discussions")
        // Pushed: the column starts on another forum and `openedCategory` pushes forum 13 (`RootTabsView.swift`, #870).
        let navigation = NavigationModel(
            dataSource: data, sessionIsLoggedIn: { true }, startupSource: pushed ? .forum(.forum(1), title: "Autre") : source,
            topicFilter: topicFilter
        )
        let root = NavigationStack { TopicsColumn(navigation: navigation, composer: nil) }
            .environment(ExperimentalSettings(store: InMemorySettingsStore()))
            // The pushed category list shows the account button, which reads the accounts (`showsAccountMenu: true`).
            .environment(AccountsModel.preview())
        // The model first, so its render counts are read before any list of it is built (an identifier can be reused).
        let model = navigation.topicList(for: source)
        let listBaseline = TopicListView.renders[ObjectIdentifier(model)] ?? [:]
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: width, height: 874)
        window.overrideUserInterfaceStyle = style
        window.rootViewController = UIHostingController(rootView: root)
        window.isHidden = false
        if pushed { navigation.openedCategory = source }
        for _ in 0..<60 {
            try await Task.sleep(for: .milliseconds(50))
            window.layoutIfNeeded()
        }
        return HostedFilteredList(window: window, model: model, page: page, listBaseline: listBaseline)
    }

    @Test(
        "Every filter draws its topics through the shared list, row and picker (#870)",
        arguments: FilterCapture.allCases, [UIUserInterfaceStyle.light, .dark]
    )
    func everyFilterUsesTheSharedListAndRows(filter: FilterCapture, style: UIUserInterfaceStyle) async throws {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        // Row builds are counted per topic id and ids repeat across runs: read what this run adds.
        let baseline = TopicRowView.builds
        let hosted = try await Self.host(filter, style: style)
        defer {
            hosted.window.isHidden = true
            hosted.window.rootViewController = nil
        }
        #expect(hosted.model.loadedFilter == filter.flag.filter)
        // `TopicRowView` itself drew every row the list built, whatever the filter.
        expectRowsDrawnThroughTopicRowView(
            hosted.page.topics, model: hosted.model, listBaseline: hosted.listBaseline, rowBaseline: baseline
        )
        #expect(!hosted.page.topics.isEmpty, "\(filter) capture has no rows")
        // The Tous / Favoris / Suivis / Lus control is the one `TopicFlagFilterPicker` of `ForumScopeBar`
        // (`MainWindow.swift:683-696` @ 87fe0d1c).
        let labels = HostedAccessibility.elements(under: hosted.window).compactMap(\.accessibilityLabel)
        for title in ["Tous", "Favoris", "Suivis", "Lus"] { #expect(labels.contains(title), "\(title) not in \(labels)") }
    }

    @Test(
        "The category list pushed by openedCategory draws every filter through the same list and rows (#870)",
        arguments: FilterCapture.allCases
    )
    func pushedCategoryUsesTheSharedListAndRows(filter: FilterCapture) async throws {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let baseline = TopicRowView.builds
        let hosted = try await Self.host(filter, pushed: true)
        defer {
            hosted.window.isHidden = true
            hosted.window.rootViewController = nil
        }
        // Forum 13 was loaded by the pushed list (the root forum answers an empty page), with the rows of this capture.
        #expect(hosted.model.loader.value?.groups.flatMap(\.topics).count == hosted.page.topics.count)
        #expect(hosted.model.loadedFilter == filter.flag.filter)
        #expect(!hosted.page.topics.isEmpty)
        expectRowsDrawnThroughTopicRowView(
            hosted.page.topics, model: hosted.model, listBaseline: hosted.listBaseline, rowBaseline: baseline
        )
    }

    /// Screenshots for the issue: only when `SHOTS_DIR` names a folder (fixture data, anonymized).
    @Test(
        "Screenshots of the four filters, light and dark (#870)",
        .enabled(if: ProcessInfo.processInfo.environment["SHOTS_DIR"] != nil), arguments: FilterCapture.allCases
    )
    func screenshots(filter: FilterCapture) async throws {
        let dir = try #require(ProcessInfo.processInfo.environment["SHOTS_DIR"])
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        for (style, name) in [(UIUserInterfaceStyle.light, "light"), (.dark, "dark")] {
            let hosted = try await Self.host(filter, style: style)
            defer {
                hosted.window.isHidden = true
                hosted.window.rootViewController = nil
            }
            let image = UIGraphicsImageRenderer(bounds: hosted.window.bounds).image { _ in
                hosted.window.drawHierarchy(in: hosted.window.bounds, afterScreenUpdates: true)
            }
            try #require(image.pngData()).write(to: URL(filePath: dir).appending(path: "\(filter)-\(name).png"))
        }
    }
}
