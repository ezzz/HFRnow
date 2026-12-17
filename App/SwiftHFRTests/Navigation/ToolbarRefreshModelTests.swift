import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// A reply held until `open()`, counting its calls, so a test can look at a list while its load is in flight.
private final class Gate: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    private var isOpen = false

    var callCount: Int { lock.withLock { calls } }

    func open() { lock.withLock { isOpen = true } }

    /// Counts the call, then returns once the gate is open (the first call, the list's own load, passes at once).
    func pass(holding: Bool) async {
        lock.withLock { calls += 1 }
        guard holding else { return }
        while !lock.withLock({ isOpen }) { await Task.yield() }
    }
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

    private func waitUntil(_ condition: () -> Bool) async {
        for _ in 0..<10_000 where !condition() { await Task.yield() }
    }

    @Test func theCategoriesTapReloadsAndTheIconSpinsMeanwhile() async {
        let gate = Gate()
        let source = FakeDataSource()
        source.forumHandler = { () async throws(ListLoadError) -> ForumListPage in
            await gate.pass(holding: gate.callCount > 0)
            return ForumListPage(forums: [ForumCategory(categoryID: .forum(1), title: "Hardware", path: "/hfr/Hardware/liste_sujet-1.htm")])
        }
        let model = ForumListModel(dataSource: source)
        await model.loadIfNeeded()
        #expect(!model.isRefreshing && gate.callCount == 1)
        let (haptics, played) = silent()
        let tap = Task { await model.refreshFromToolbar(haptics: haptics) }
        await waitUntil { model.isRefreshing && gate.callCount == 2 }
        #expect(model.isRefreshing)
        // Disabled while it loads: a second tap starts nothing.
        #expect(await model.refreshFromToolbar(haptics: haptics) == false)
        #expect(gate.callCount == 2)
        gate.open()
        #expect(await tap.value)
        #expect(!model.isRefreshing)
        #expect(played() == [.impact(.light), .impact(.light)])
    }

    @Test func aFailedCategoriesLoadIsRetriedByTheTap() async {
        let gate = Gate()
        let source = FakeDataSource()
        source.forumHandler = { () async throws(ListLoadError) -> ForumListPage in
            await gate.pass(holding: false)
            if gate.callCount == 1 { throw .offline }
            return ForumListPage(forums: [ForumCategory(categoryID: .forum(1), title: "Hardware", path: "/hfr/Hardware/liste_sujet-1.htm")])
        }
        let model = ForumListModel(dataSource: source)
        await model.loadIfNeeded()
        #expect(model.stateRows == [.error("Erreur : Vérifie ta connexion puis réessaie.")])
        let (haptics, _) = silent()
        #expect(await model.refreshFromToolbar(haptics: haptics))
        #expect(model.stateRows.isEmpty && model.showsRows)
    }

    @Test func theTopicListTapReloadsThePageOnScreen() async {
        let gate = Gate()
        let source = FakeDataSource()
        source.topicHandler = { _, page async throws(ListLoadError) -> TopicListPage in
            await gate.pass(holding: gate.callCount > 0)
            return topicPage(page: page)
        }
        let model = TopicListModel(source: .forum(.forum(1), title: "Hardware"), dataSource: source, isLoggedIn: { true })
        await model.loadIfNeeded()
        #expect(!model.isRefreshing && gate.callCount == 1)
        let (haptics, _) = silent()
        let tap = Task { await model.refreshFromToolbar(haptics: haptics) }
        await waitUntil { model.isRefreshing && gate.callCount == 2 }
        #expect(model.isRefreshing)
        #expect(await model.refreshFromToolbar(haptics: haptics) == false)
        #expect(gate.callCount == 2)
        gate.open()
        _ = await tap.value
        #expect(!model.isRefreshing)
    }

    @Test func theMessagesTapReloadsThePageOnScreen() async {
        let gate = Gate()
        let source = FakePrivateMessages()
        source.handler = { page async throws(ListLoadError) -> PrivateMessageListPage in
            await gate.pass(holding: gate.callCount > 0)
            return messagePage(page: page)
        }
        let model = MessageListModel(source: source, isLoggedIn: { true })
        await model.onAppear()
        #expect(!model.isRefreshing && gate.callCount == 1)
        let (haptics, _) = silent()
        let tap = Task { await model.refreshFromToolbar(haptics: haptics) }
        await waitUntil { model.isRefreshing && gate.callCount == 2 }
        #expect(model.isRefreshing)
        #expect(await model.refreshFromToolbar(haptics: haptics) == false)
        #expect(gate.callCount == 2)
        gate.open()
        _ = await tap.value
        #expect(!model.isRefreshing)
    }
}
