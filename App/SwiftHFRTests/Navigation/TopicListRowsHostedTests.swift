import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1510: on device, each return to Favoris cost 0.5–0.7 s of main thread, about 60 % rebuilding every row and about 45 % routing
/// the links of every row's context menu. The menus now route only when they open; a row is a view of values, equal while what
/// it shows is the same; the groups are kept until their inputs change. Hosted as the iPhone route builds it (`TopicsColumn`),
/// on a forum list whose rows are flagged and unread, so « Lu » can run.
@MainActor
@Suite(.serialized)
struct TopicListRowsHostedTests {
    /// Twelve flagged, unread topics of forum 13, each with a last page and a last post (two minutes old) to route.
    private static let topics: [TopicSummary] = (1...12).map { number in
        TopicSummary(
            topicID: TopicID(category: .forum(13), topic: 9_000 + number), title: "Sujet \(number)",
            path: "/forum2.php?config=hfr.inc&cat=13&post=\(9_000 + number)&page=1",
            pageCount: 3, lastPagePath: "/forum2.php?config=hfr.inc&cat=13&post=\(9_000 + number)&page=3",
            lastPost: LastPost(
                author: "user1", path: "/forum2.php?config=hfr.inc&cat=13&post=\(9_000 + number)&page=3#t\(number)",
                date: Date.now.addingTimeInterval(-120)
            ),
            flagPath: "/flag\(number)", readState: .unread
        )
    }

    private static let source = TopicSource.forum(.forum(13), title: "Discussions")

    private static func dataSource() -> FakeDataSource {
        let data = FakeDataSource()
        let page = TopicListPage(topics: topics, navigation: PageNavigation(current: 1, last: 1, nextPath: nil, previousPath: nil))
        data.topicHandler = { _, _ in page }
        return data
    }

    private struct Hosted {
        let window: UIWindow
        let navigation: NavigationModel
        let model: TopicListModel

        @MainActor func close() {
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    private static func settle(frames: Int = 10) async {
        for _ in 0..<frames { try? await Task.sleep(for: .milliseconds(17)) }
    }

    /// The list shown through `TopicsColumn`; `clock`, when given, is the time its loader reads from the start.
    private func host(at clock: Date? = nil) async throws -> Hosted {
        let navigation = NavigationModel(dataSource: Self.dataSource(), sessionIsLoggedIn: { true }, startupSource: Self.source)
        if let clock { navigation.topicList(for: Self.source).loader.clock = { clock } }
        let root = NavigationStack { TopicsColumn(navigation: navigation, composer: nil) }
            .environment(ExperimentalSettings(store: InMemorySettingsStore()))
            .environment(AccountsModel.preview())
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = UIHostingController(rootView: root)
        window.isHidden = false
        let model = navigation.topicList(for: Self.source)
        let deadline = ContinuousClock.now + .seconds(30)
        func rowsShown() -> Bool { TopicListView.renders[ObjectIdentifier(model)]?[.row(Self.topics[3].id)] != nil }
        while ContinuousClock.now < deadline, model.loader.value == nil || !rowsShown() {
            await Self.settle(frames: 1)
            window.layoutIfNeeded()
        }
        await Self.settle(frames: 20)
        return Hosted(window: window, navigation: navigation, model: model)
    }

    /// A list model with the twelve topics loaded, not shown.
    private func loadedModel() async -> TopicListModel {
        let model = TopicListModel(source: Self.source, dataSource: Self.dataSource(), isLoggedIn: { true })
        await model.loadIfNeeded()
        return model
    }

    /// One list's menu actions, as `TopicListView` keeps one per list.
    private let actions = TopicListRowActions()

    /// `topic`'s row as `TopicListView` builds it, with the model's values now.
    private func row(_ topic: TopicSummary, of model: TopicListModel, now: Date) -> TopicListRow {
        let states = model.rowStates(of: model.displayedGroups, selection: nil, now: now)
        return TopicListRow(
            topic: topic, state: states[topic.id] ?? TopicListRowState(), model: model, filtering: nil, actions: actions
        )
    }

    @Test("Showing the list routes no row link: the menus route theirs when they open (#1510)")
    func firstRenderRoutesNoLink() async throws {
        // Per topic id: other suites of the process route their own topics' links meanwhile.
        let ids = Set(Self.topics.map(\.id))
        func reads() -> Int { TopicQuickActions.linkReads.withLock { $0.filter { ids.contains($0.key) }.values.reduce(0, +) } }
        let before = reads()
        let hosted = try await host()
        defer { hosted.close() }
        let renders = TopicListView.renders[ObjectIdentifier(hosted.model)] ?? [:]
        #expect(renders[.row(Self.topics[0].id)] != nil, "the rows were built")
        #expect(reads() - before == 0)
    }

    @Test("« Lu » on one row changes that row's value only (#1510)")
    func markReadChangesOnlyItsRow() async {
        let model = await loadedModel()
        let marked = Self.topics[1], other = Self.topics[2]
        let now = model.loader.loadedAt
        let markedBefore = row(marked, of: model, now: now), otherBefore = row(other, of: model, now: now)
        model.markRead(marked)
        let markedAfter = row(marked, of: model, now: now), otherAfter = row(other, of: model, now: now)
        #expect(markedAfter != markedBefore && markedAfter.state.markedRead)
        #expect(otherAfter == otherBefore, "another row's value changed: \(otherBefore.state) → \(otherAfter.state)")
    }

    @Test("A later load of the same page makes every row's value differ, so its relative date is drawn again (#1510)")
    func laterLoadChangesTheRowValues() async {
        let model = await loadedModel()
        let topic = Self.topics[3]
        let first = model.loader.loadedAt
        let before = row(topic, of: model, now: first)
        // Three hours later, HFR answers the same page: « il y a 2 min » is now « il y a 3 h ».
        let later = first.addingTimeInterval(3 * 3600)
        model.loader.clock = { later }
        await model.refresh()
        #expect(model.loader.loadedAt == later)
        let after = row(topic, of: model, now: model.loader.loadedAt)
        #expect(after.topic == before.topic)
        #expect(after != before, "a row equal to the one of the first load keeps its old date")
        #expect(after.state.now == later)
    }

    /// The fixture's last-post date, and a clock two minutes after it.
    private static var lastPostDate: Date { topics[0].lastPost?.date ?? .distantPast }
    private static var twoMinutesLater: Date { lastPostDate.addingTimeInterval(120) }

    /// The accessibility labels of the hosted window (a row's label holds its info line).
    private static func labels(in window: UIWindow) -> [String] {
        HostedAccessibility.elements(under: window).compactMap(\.accessibilityLabel)
    }

    /// Whether a row says `TopicRowInfoLine`'s label of the fixture's last post at `now`.
    private static func showsAge(at now: Date, in window: UIWindow) -> Bool {
        let label = TopicRowInfoLine.dateLabel(lastPostDate, now: now)
        return labels(in: window).contains { $0.contains("user1 - \(label)") }
    }

    @Test("Shown, the same page loaded three hours later tells the new age (#1510)")
    func laterLoadRedrawsTheLabel() async throws {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let hosted = try await host(at: Self.twoMinutesLater)
        defer { hosted.close() }
        #expect(Self.showsAge(at: Self.twoMinutesLater, in: hosted.window), "\(Self.labels(in: hosted.window))")
        let later = Self.twoMinutesLater.addingTimeInterval(3 * 3600)
        hosted.model.loader.clock = { later }
        await hosted.model.refresh()
        await Self.settle(frames: 20)
        hosted.window.layoutIfNeeded()
        #expect(Self.showsAge(at: later, in: hosted.window), "\(Self.labels(in: hosted.window))")
        #expect(!Self.showsAge(at: Self.twoMinutesLater, in: hosted.window), "\(Self.labels(in: hosted.window))")
    }

    @Test("Back on the list 40 minutes later, with no reload, the rows tell the new age (#1510)")
    func backToTheListRedrawsTheAge() async throws {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let hosted = try await host(at: Self.twoMinutesLater)
        defer { hosted.close() }
        let loadedAt = hosted.model.loader.loadedAt
        #expect(Self.showsAge(at: Self.twoMinutesLater, in: hosted.window), "\(Self.labels(in: hosted.window))")
        // Another list covers this one (a pushed category, as a reader would), then the user comes back 40 minutes later.
        hosted.navigation.openedCategory = .forum(.forum(14), title: "Autre")
        await Self.settle(frames: 40)
        let later = Self.twoMinutesLater.addingTimeInterval(40 * 60)
        hosted.model.loader.clock = { later }
        hosted.navigation.openedCategory = nil
        await Self.settle(frames: 40)
        hosted.window.layoutIfNeeded()
        // A paged forum list is not reloaded when it shows again (`TopicListModel.onAppear`): only the age moved.
        #expect(hosted.model.loader.loadedAt == loadedAt)
        #expect(Self.showsAge(at: later, in: hosted.window), "\(Self.labels(in: hosted.window))")
    }

    @Test("The Messages list tells its rows' age against its load (#1510)")
    func messageRowsTellTheirAgeAgainstTheLoad() async throws {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let posted = Date.now.addingTimeInterval(-300)
        var summary = TopicSummary(
            topicID: TopicID(category: .privateMessages, topic: 77), title: "Sujet 77",
            path: "/forum2.php?config=hfr.inc&cat=prive&post=77&page=1", starterOrInterlocutors: "user2", readState: .read
        )
        summary.lastPost = LastPost(author: "user2", path: "/forum2.php?config=hfr.inc&cat=prive&post=77&page=1#bas", date: posted)
        let page = PrivateMessageListPage(
            threads: [PrivateMessageThread(summary: summary, interlocutors: ["user2"])],
            navigation: PageNavigation(current: 1, last: 1, isExact: true, nextPath: nil, previousPath: nil)
        )
        let source = FakePrivateMessages()
        source.handler = { _ in page }
        let model = MessageListModel(source: source, isLoggedIn: { true })
        let first = posted.addingTimeInterval(300)
        model.loader.clock = { first }
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = UIHostingController(rootView: NavigationStack { MessageListView(model: model, composer: nil) }
            .environment(ExperimentalSettings(store: InMemorySettingsStore()))
            .environment(AccountsModel.preview()))
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        func shows(_ now: Date) -> Bool {
            let age = MessageRowInfoLine.age(of: posted, now: now)
            return Self.labels(in: window).contains { $0.contains("user2 - \(age)") }
        }
        let deadline = ContinuousClock.now + .seconds(30)
        while ContinuousClock.now < deadline, !shows(first) { await Self.settle(frames: 1) }
        #expect(shows(first), "\(Self.labels(in: window))")
        // Three hours later the same page loads again: « 5 min » becomes « 3 h ».
        let later = first.addingTimeInterval(3 * 3600)
        model.loader.clock = { later }
        await model.refresh()
        await Self.settle(frames: 20)
        window.layoutIfNeeded()
        #expect(shows(later), "\(Self.labels(in: window))")
    }

    @Test("A selection groups nothing; a reload groups once (#1510)")
    func selectionGroupsNothing() async throws {
        let hosted = try await host()
        defer { hosted.close() }
        let model = hosted.model
        let groupings = model.groupings
        let bodies = TopicListView.renders[ObjectIdentifier(model)]?[.body] ?? 0

        hosted.navigation.selectedTopic = Self.topics[2]
        await Self.settle()
        #expect((TopicListView.renders[ObjectIdentifier(model)]?[.body] ?? 0) > bodies, "the list saw the selection")
        #expect(model.groupings == groupings, "groupings on a selection: \(model.groupings - groupings)")

        let beforeReload = model.groupings
        await model.refresh()
        await Self.settle()
        #expect(model.groupings - beforeReload == 1, "groupings on a reload: \(model.groupings - beforeReload)")
    }

    /// #1711: selecting a row (any layout shares `navigation.selectedTopic`) marks it visited; the mark stays when another is selected.
    @Test("An opened row reads as visited and keeps it when another is selected (#1711)")
    func openedRowReadsAsVisited() async throws {
        let hosted = try await host()
        defer { hosted.close() }
        let model = hosted.model
        hosted.navigation.selectedTopic = Self.topics[2]
        await Self.settle()
        #expect(model.isMarkedRead(Self.topics[2]) && !model.isMarkedRead(Self.topics[3]))
        hosted.navigation.selectedTopic = Self.topics[3]
        await Self.settle()
        #expect(model.isMarkedRead(Self.topics[2]) && model.isMarkedRead(Self.topics[3]))
    }

    private static func collectionView(in view: UIView) -> UICollectionView? {
        if let collection = view as? UICollectionView { return collection }
        return view.subviews.lazy.compactMap { collectionView(in: $0) }.first
    }

    @Test("A one-line topic row is about 52 pt high at the default settings, as legacy, not 64 (#1677: the row's insets reach the list)")
    func rowTakesTheDensityInsets() async throws {
        let hosted = try await host()
        defer { hosted.close() }
        let root = try #require(hosted.window.rootViewController?.view)
        let collection = try #require(Self.collectionView(in: root))
        let heights = collection.visibleCells.map(\.frame.height).filter { $0 > 30 }
        #expect(!heights.isEmpty)
        // Legacy 52.0 (Mac measure, #1677); the system's default insets gave 64.3.
        #expect(heights.allSatisfy { (48...56).contains($0) }, "\(heights)")
    }
}
