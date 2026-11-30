import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1510: a change of the list's model touches only the rows it concerns. On device, each return to Favoris cost 0.5–0.7 s of
/// main thread, about 60 % rebuilding every row and about 45 % routing the links of every row's context menu. Hosted as the
/// iPhone route builds it (`TopicsColumn`), on a forum list whose rows are flagged and unread, so « Lu » can run.
@MainActor
@Suite(.serialized)
struct TopicListRowsHostedTests {
    private typealias Part = TopicListView.RenderPart

    /// Twelve flagged, unread topics of forum 13, each with a last page and a last post to route.
    private static let topics: [TopicSummary] = (1...12).map { number in
        TopicSummary(
            topicID: TopicID(category: .forum(13), topic: 9_000 + number), title: "Sujet \(number)",
            path: "/forum2.php?config=hfr.inc&cat=13&post=\(9_000 + number)&page=1",
            pageCount: 3, lastPagePath: "/forum2.php?config=hfr.inc&cat=13&post=\(9_000 + number)&page=3",
            lastPost: LastPost(
                author: "user1", path: "/forum2.php?config=hfr.inc&cat=13&post=\(9_000 + number)&page=3#t\(number)", date: nil
            ),
            flagPath: "/flag\(number)", readState: .unread
        )
    }

    private struct Hosted {
        let window: UIWindow
        let navigation: NavigationModel
        let model: TopicListModel

        func close() {
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    private static func settle(frames: Int = 10) async {
        for _ in 0..<frames { try? await Task.sleep(for: .milliseconds(17)) }
    }

    private func host() async throws -> Hosted {
        let data = FakeDataSource()
        let page = TopicListPage(topics: Self.topics, navigation: PageNavigation(current: 1, last: 1, nextPath: nil, previousPath: nil))
        data.topicHandler = { _, _ in page }
        let source = TopicSource.forum(.forum(13), title: "Discussions")
        let navigation = NavigationModel(dataSource: data, sessionIsLoggedIn: { true }, startupSource: source)
        let root = NavigationStack { TopicsColumn(navigation: navigation, composer: nil) }
            .environment(ExperimentalSettings(store: InMemorySettingsStore()))
            .environment(AccountsModel.preview())
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = UIHostingController(rootView: root)
        window.isHidden = false
        let model = navigation.topicList(for: source)
        let deadline = ContinuousClock.now + .seconds(30)
        func rowsShown() -> Bool { TopicListView.renders[ObjectIdentifier(model)]?[.row(Self.topics[3].id)] != nil }
        while ContinuousClock.now < deadline, model.loader.value == nil || !rowsShown() {
            await Self.settle(frames: 1)
            window.layoutIfNeeded()
        }
        await Self.settle(frames: 20)
        return Hosted(window: window, navigation: navigation, model: model)
    }

    /// The parts built since `baseline`, with how many builds each.
    private static func builds(of model: TopicListModel, since baseline: [Part: Int]) -> [Part: Int] {
        (TopicListView.renders[ObjectIdentifier(model)] ?? [:]).reduce(into: [:]) { result, entry in
            let delta = entry.value - (baseline[entry.key] ?? 0)
            if delta > 0 { result[entry.key] = delta }
        }
    }

    @Test("Showing the list routes no row link: the menus route theirs when they open (#1510)")
    func firstRenderRoutesNoLink() async throws {
        let before = TopicQuickActions.linkReads.load(ordering: .relaxed)
        let hosted = try await host()
        defer { hosted.close() }
        let renders = TopicListView.renders[ObjectIdentifier(hosted.model)] ?? [:]
        #expect(renders[.row(Self.topics[0].id)] != nil, "the rows were built")
        #expect(TopicQuickActions.linkReads.load(ordering: .relaxed) - before == 0)
    }

    @Test("« Lu » on one row rebuilds that row and leaves the others alone (#1510)")
    func markReadRebuildsOnlyItsRow() async throws {
        let hosted = try await host()
        defer { hosted.close() }
        let marked = Self.topics[1], other = Self.topics[2], third = Self.topics[3]
        let baseline = TopicListView.renders[ObjectIdentifier(hosted.model)] ?? [:]
        #expect(baseline[.row(other.id)] != nil && baseline[.row(third.id)] != nil, "the rows are on screen")

        hosted.model.markRead(marked)
        await Self.settle()
        let delta = Self.builds(of: hosted.model, since: baseline)
        #expect(hosted.model.isMarkedRead(marked))
        #expect(delta[.row(marked.id)] != nil, "the marked row is drawn again: \(delta)")
        #expect(delta[.row(other.id)] == nil && delta[.row(third.id)] == nil, "other rows rebuilt: \(delta)")
    }

    @Test("A selection groups nothing and rebuilds only the rows it changes; a reload groups once (#1510)")
    func selectionGroupsNothing() async throws {
        let hosted = try await host()
        defer { hosted.close() }
        let model = hosted.model
        let groupings = model.groupings
        let baseline = TopicListView.renders[ObjectIdentifier(model)] ?? [:]

        hosted.navigation.selectedTopic = Self.topics[2]
        await Self.settle()
        let delta = Self.builds(of: model, since: baseline)
        #expect(model.groupings == groupings, "groupings on a selection: \(model.groupings - groupings)")
        #expect(delta[.body] != nil, "the list saw the selection")
        #expect(delta[.row(Self.topics[2].id)] != nil, "the selected row is drawn again: \(delta)")
        #expect(delta[.row(Self.topics[3].id)] == nil, "an unselected row rebuilt: \(delta)")

        let beforeReload = model.groupings
        await model.refresh()
        await Self.settle()
        #expect(model.groupings - beforeReload == 1, "groupings on a reload: \(model.groupings - beforeReload)")
    }
}
