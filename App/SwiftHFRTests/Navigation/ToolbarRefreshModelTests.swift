import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// Counts the calls a fake source received.
private final class CallCount: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    var value: Int { lock.withLock { calls } }

    /// Counts one more call and gives its number, from 1.
    func next() -> Int { lock.withLock { calls += 1; return calls } }
}

/// The pages a fake source was asked for, in order.
private final class Pages: @unchecked Sendable {
    private let lock = NSLock()
    private var pages: [Int] = []
    var all: [Int] { lock.withLock { pages } }
    func record(_ page: Int) { lock.withLock { pages.append(page) } }
}

/// #1309: the « Actualiser » button of Catégories, the topic lists and Messages (`MainWindow.swift:206-218`, `:835-846`,
/// `MPListView.swift:668-676` @ 87fe0d1c): the icon spins (`isRefreshing`) while a load runs, a tap reloads, and a tap during a load
/// does nothing (legacy's button is disabled then).
@MainActor
struct ToolbarRefreshModelTests {
    private func silent() -> (HapticFeedback, () -> [HapticFeedback.Kind]) {
        final class Box { var played: [HapticFeedback.Kind] = [] }
        let box = Box()
        return (HapticFeedback(store: InMemorySettingsStore([:])) { box.played.append($0) }, { box.played })
    }

    /// Taps « Actualiser » and returns once the source holds the call (`CheckGate`, a signal: no yield or time budget a slow
    /// machine can exhaust); a tap that never reaches the source fails the test instead of hanging it.
    private func tapHeld(by held: CheckGate, _ refresh: @escaping @MainActor () async -> Bool) async -> Task<Bool, Never> {
        let tap = Task {
            let refreshed = await refresh()
            await held.finish()
            return refreshed
        }
        #expect(await held.entered(), "the tap never reached the source")
        return tap
    }

    @Test func theCategoriesTapReloadsAndTheIconSpinsMeanwhile() async {
        let calls = CallCount()
        let held = CheckGate()
        let source = FakeDataSource()
        source.forumHandler = { () async throws(ListLoadError) -> ForumListPage in
            // The first call, the list's own load, passes at once.
            if calls.next() > 1 { await held.wait() }
            return ForumListPage(forums: [ForumCategory(categoryID: .forum(1), title: "Hardware", path: "/hfr/Hardware/liste_sujet-1.htm")])
        }
        let model = ForumListModel(dataSource: source)
        await model.loadIfNeeded()
        #expect(!model.isRefreshing && calls.value == 1)
        let (haptics, played) = silent()
        let tap = await tapHeld(by: held) { await model.refreshFromToolbar(haptics: haptics) }
        #expect(model.isRefreshing)
        // Disabled while it loads: a second tap starts nothing.
        #expect(await model.refreshFromToolbar(haptics: haptics) == false)
        #expect(calls.value == 2)
        await held.open()
        #expect(await tap.value)
        #expect(!model.isRefreshing)
        #expect(played() == [.impact(.light), .impact(.light)])
    }

    @Test func aFailedCategoriesLoadIsRetriedByTheTap() async {
        let calls = CallCount()
        let source = FakeDataSource()
        source.forumHandler = { () async throws(ListLoadError) -> ForumListPage in
            if calls.next() == 1 { throw .offline }
            return ForumListPage(forums: [ForumCategory(categoryID: .forum(1), title: "Hardware", path: "/hfr/Hardware/liste_sujet-1.htm")])
        }
        let model = ForumListModel(dataSource: source)
        await model.loadIfNeeded()
        #expect(model.stateRows == [.error("Erreur : Vérifiez votre connexion puis réessayez.")])
        let (haptics, _) = silent()
        #expect(await model.refreshFromToolbar(haptics: haptics))
        #expect(model.stateRows.isEmpty && model.showsRows)
    }

    @Test func theTopicListTapReloadsThePageOnScreen() async {
        let calls = CallCount()
        let held = CheckGate()
        let source = FakeDataSource()
        source.topicHandler = { _, page async throws(ListLoadError) -> TopicListPage in
            // The first call, the list's own load, passes at once.
            if calls.next() > 1 { await held.wait() }
            return topicPage(page: page)
        }
        let model = TopicListModel(source: .forum(.forum(1), title: "Hardware"), dataSource: source, isLoggedIn: { true })
        await model.loadIfNeeded()
        #expect(!model.isRefreshing && calls.value == 1)
        let (haptics, _) = silent()
        let tap = await tapHeld(by: held) { await model.refreshFromToolbar(haptics: haptics) }
        #expect(model.isRefreshing)
        #expect(await model.refreshFromToolbar(haptics: haptics) == false)
        #expect(calls.value == 2)
        await held.open()
        _ = await tap.value
        #expect(!model.isRefreshing)
    }

    @Test func theMessagesTapReloadsThePageOnScreen() async {
        let calls = CallCount()
        let held = CheckGate()
        let source = FakePrivateMessages()
        source.handler = { page async throws(ListLoadError) -> PrivateMessageListPage in
            // The first call, the list's own load, passes at once.
            if calls.next() > 1 { await held.wait() }
            return messagePage(page: page)
        }
        let model = MessageListModel(source: source, isLoggedIn: { true })
        await model.onAppear()
        #expect(!model.isRefreshing && calls.value == 1)
        let (haptics, _) = silent()
        let tap = await tapHeld(by: held) { await model.refreshFromToolbar(haptics: haptics) }
        #expect(model.isRefreshing)
        #expect(await model.refreshFromToolbar(haptics: haptics) == false)
        #expect(calls.value == 2)
        await held.open()
        _ = await tap.value
        #expect(!model.isRefreshing)
    }

    /// Legacy's `refreshToolbarButton()` calls `load(shouldTriggerHaptic: true)`, `pageURL: nil`: the forum's first page
    /// (`MainWindow.swift:72-79`, `:381-384` @ 87fe0d1c).
    @Test func theTopicListTapGoesBackToPageOne() async {
        let source = FakeDataSource()
        let pages = Pages()
        source.topicHandler = { _, page async throws(ListLoadError) -> TopicListPage in
            pages.record(page)
            return topicPage(page: page)
        }
        let model = TopicListModel(source: .forum(.forum(1), title: "Hardware"), dataSource: source, isLoggedIn: { true })
        await model.loadIfNeeded()
        await model.loadPage(2, exact: true)
        #expect(pages.all == [1, 2])
        let (haptics, _) = silent()
        #expect(await model.refreshFromToolbar(haptics: haptics))
        #expect(pages.all == [1, 2, 1])
    }

    /// Legacy plays `refreshCompleted()` whether the load succeeded or failed (`MainWindow.swift:39-41`, `:99-101`;
    /// `MPListView.swift:296-297` @ 87fe0d1c).
    @Test func aTapPlaysTheCompletionHapticAfterAFailedLoadToo() async {
        let source = FakeDataSource()
        source.forumHandler = { () async throws(ListLoadError) -> ForumListPage in throw .offline }
        let model = ForumListModel(dataSource: source)
        await model.loadIfNeeded()
        let (haptics, played) = silent()
        #expect(await model.refreshFromToolbar(haptics: haptics) == false)
        #expect(played() == [.impact(.light), .impact(.light)])

        let topics = FakeDataSource()
        topics.topicHandler = { _, _ async throws(ListLoadError) -> TopicListPage in throw .offline }
        let topicModel = TopicListModel(source: .forum(.forum(1), title: "Hardware"), dataSource: topics, isLoggedIn: { true })
        await topicModel.loadIfNeeded()
        let (topicHaptics, topicPlayed) = silent()
        #expect(await topicModel.refreshFromToolbar(haptics: topicHaptics) == false)
        #expect(topicPlayed() == [.impact(.light), .impact(.light)])

        let messages = FakePrivateMessages()
        messages.handler = { _ async throws(ListLoadError) -> PrivateMessageListPage in throw .offline }
        let messageModel = MessageListModel(source: messages, isLoggedIn: { true })
        await messageModel.onAppear()
        let (messageHaptics, messagePlayed) = silent()
        #expect(await messageModel.refreshFromToolbar(haptics: messageHaptics) == false)
        #expect(messagePlayed() == [.impact(.light), .impact(.light)])
    }

    /// Legacy's Favoris load returns before `refreshCompleted()` on an error (`Favorites.swift:265-277` @ 87fe0d1c).
    @Test func aFailedTapOnFavorisPlaysNoCompletionHaptic() async {
        let source = FakeDataSource()
        source.favoritesHandler = { _ async throws(ListLoadError) -> FavoritesPage in throw .offline }
        let model = TopicListModel(source: .favorites, dataSource: source, favorites: favoritesOptions())
        await model.loadIfNeeded()
        let (haptics, played) = silent()
        #expect(await model.refreshFromToolbar(haptics: haptics) == false)
        #expect(played() == [.impact(.light)])
    }

    /// The icon is `.primary` on Favoris and Messages, the window tint on Catégories and a forum's topic list
    /// (`MainToolbar.swift:51-56`, `MainWindow.swift:210-216`, `:381-392` @ 87fe0d1c).
    @Test func onlyFavorisAndMessagesDrawTheIconInPrimary() {
        let source = FakeDataSource()
        #expect(!ForumListModel(dataSource: source).refreshUsesPrimaryStyle)
        #expect(!TopicListModel(source: .forum(.forum(1), title: "Hardware"), dataSource: source).refreshUsesPrimaryStyle)
        #expect(TopicListModel(source: .favorites, dataSource: source, favorites: favoritesOptions()).refreshUsesPrimaryStyle)
        #expect(MessageListModel(source: FakePrivateMessages(), isLoggedIn: { true }).refreshUsesPrimaryStyle)
    }
}
