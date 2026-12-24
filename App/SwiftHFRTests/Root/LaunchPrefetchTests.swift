import Foundation
import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The requests of both fakes, in the order they were sent.
private final class RequestLog: @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [String] = []
    var requests: [String] { lock.withLock { recorded } }
    func add(_ request: String) { lock.withLock { recorded.append(request) } }
}

/// #1712: at launch, with a current account, Favoris then the MP list load once in the background (legacy
/// `startColdLaunchPrefetchIfNeeded`, `MainWindow.swift:1569-1594` @ 87fe0d1c). The requests are counted.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(5)))
struct LaunchPrefetchTests {
    private struct Fixture {
        let model: RootModel
        let log = RequestLog()
        let data = FakeDataSource()
        let messages = FakePrivateMessages()
        /// Conversations handed to the notification ledger as seen.
        let seen = RequestLog()

        @MainActor
        init(initial: SidebarDestination = .tab(.categories)) {
            data.favoritesHandler = { [log] _ in
                log.add("favoris")
                return FavoritesPage(sections: [favoriteSection(13, [favoriteTopic(1)])])
            }
            messages.handler = { [log] page in
                log.add("messages")
                return messagePage(page: page)
            }
            let forums = ForumListModel(dataSource: data)
            model = RootModel(
                forums: forums,
                categories: NavigationModel(dataSource: data, forums: forums, sessionIsLoggedIn: { true }),
                favorites: NavigationModel(
                    dataSource: data, forums: forums, sessionIsLoggedIn: { true },
                    startupSource: TopicSource(mode: .flagsAndFavorites)
                ),
                messages: MessageListModel(source: messages, isLoggedIn: { true }, ledgerSeen: { [seen] _ in seen.add("seen") }),
                store: InMemorySettingsStore(), initial: initial
            )
        }

        @MainActor var favorites: TopicListModel? { model.favorites.selectedSource.map { model.favorites.topicList(for: $0) } }
    }

    @Test func favorisThenMessagesLoadOnce() async {
        let fixture = Fixture()
        let prefetch = LaunchPrefetch()
        await prefetch.run(fixture.model, hasAccount: true)
        #expect(fixture.log.requests == ["favoris", "messages"])
        #expect(fixture.favorites?.loader.value != nil)
        #expect(fixture.model.messages.loader.value != nil)

        // The window active again, and the root of another account: legacy does not start it again.
        await prefetch.run(fixture.model, hasAccount: true)
        let other = Fixture()
        await prefetch.run(other.model, hasAccount: true)
        #expect(fixture.log.requests == ["favoris", "messages"])
        #expect(other.log.requests.isEmpty)
    }

    @Test func nothingLoadsLoggedOutAndALoginAfterALogoutLoadsAgain() async {
        let prefetch = LaunchPrefetch()
        let loggedOut = Fixture()
        await prefetch.run(loggedOut.model, hasAccount: false)
        #expect(loggedOut.log.requests.isEmpty && loggedOut.data.requests.isEmpty)

        await prefetch.run(Fixture().model, hasAccount: true)
        await prefetch.run(loggedOut.model, hasAccount: false)
        let again = Fixture()
        await prefetch.run(again.model, hasAccount: true)
        #expect(again.log.requests == ["favoris", "messages"])
    }

    /// Messages waits for Favoris, and the load Favoris' own screen started is not sent twice.
    @Test func messagesWaitsForTheFavorisLoadOfTheScreen() async throws {
        let fixture = Fixture(initial: .tab(.favorites))
        let gate = ReaderGate()
        fixture.data.favoritesHandler = { [log = fixture.log] _ in
            log.add("favoris")
            await gate.wait()
            return FavoritesPage(sections: [favoriteSection(13, [favoriteTopic(1)])])
        }
        let list = try #require(fixture.favorites)
        let screen = Task { await list.loadIfNeeded() }
        await gate.untilArrived()
        let prefetch = LaunchPrefetch()
        let run = Task { await prefetch.run(fixture.model, hasAccount: true) }
        for _ in 0..<20 { await Task.yield() }
        #expect(fixture.log.requests == ["favoris"], "Messages did not wait for Favoris")
        await gate.open()
        await screen.value
        await run.value
        #expect(fixture.log.requests == ["favoris", "messages"])
    }

    /// A failed Favoris load does not keep Messages from loading (legacy waits for the end of the load, not its success).
    @Test func messagesLoadsAfterAFailedFavoris() async {
        let fixture = Fixture()
        fixture.data.favoritesHandler = { [log = fixture.log] _ async throws(ListLoadError) -> FavoritesPage in
            log.add("favoris")
            throw .offline
        }
        await LaunchPrefetch().run(fixture.model, hasAccount: true)
        #expect(fixture.log.requests == ["favoris", "messages"])
    }

    /// The window left during the Favoris load: Messages is not asked for, and the run starts again on return (#1404).
    @Test func aRunStoppedByTheBackgroundStartsAgain() async {
        let fixture = Fixture()
        let gate = ReaderGate()
        let calls = ReaderCallCounter()
        fixture.data.favoritesHandler = { [log = fixture.log] _ in
            log.add("favoris")
            if calls.next() == 1 { await gate.wait() }
            return FavoritesPage(sections: [favoriteSection(13, [favoriteTopic(1)])])
        }
        let prefetch = LaunchPrefetch()
        let run = Task { await prefetch.run(fixture.model, hasAccount: true) }
        await gate.untilArrived()
        prefetch.stop(fixture.model)
        #expect(fixture.favorites?.loader.isLoading == false)
        await gate.open()
        await run.value
        #expect(fixture.log.requests == ["favoris"], "a request was sent after the window left")

        await prefetch.run(fixture.model, hasAccount: true)
        #expect(fixture.log.requests == ["favoris", "favoris", "messages"])
        #expect(fixture.favorites?.loader.value != nil)
    }

    /// A conversation only prefetched was not seen by the member, so a background check may still notify it; the list shown records it.
    @Test func whatIsOnlyPrefetchedIsNotRecordedAsSeen() async {
        let fixture = Fixture()
        await LaunchPrefetch().run(fixture.model, hasAccount: true)
        #expect(fixture.seen.requests.isEmpty)
        await fixture.model.messages.onAppear()
        #expect(fixture.seen.requests == ["seen"])
    }

    @Test func aListShownDuringItsPrefetchIsRecordedAsSeen() async {
        let fixture = Fixture()
        let gate = ReaderGate()
        fixture.messages.handler = { page in
            await gate.wait()
            return messagePage(page: page)
        }
        let load = Task { await fixture.model.messages.prefetch() }
        await gate.untilArrived()
        await fixture.model.messages.onAppear()
        await gate.open()
        await load.value
        #expect(fixture.messages.requests == [1])
        #expect(fixture.seen.requests == ["seen"])
    }
}

/// The same from the real root, opened on Catégories: neither list's screen was ever shown.
@MainActor
@Suite(.serialized, .timeLimit(.minutes(5)))
struct LaunchPrefetchHostedTests: ReaderWebTesting {
    private struct Host: View {
        let environment: AppEnvironment

        var body: some View {
            RootNavigationView(
                environment: environment, lastDestination: .constant(.tab(.categories)), launchPrefetch: LaunchPrefetch(),
                store: InMemorySettingsStore(), badges: FakeMPDelivery()
            )
            .environment(\.scenePhase, .active)
        }
    }

    private func environment(_ data: FakeDataSource, _ messages: FakePrivateMessages, account: String?) -> AppEnvironment {
        let live = AppEnvironment.make(session: HFRSession(), accountName: nil)
        return AppEnvironment(
            session: live.session, dataSource: data, visibility: live.visibility, currentAccountName: account,
            topicPages: FakeTopicPages(), reader: live.reader, privateMessages: messages, composer: nil,
            filteredPosts: live.filteredPosts, favoriteStores: live.favoriteStores, flagActions: nil, memberAvatars: nil,
            pseudoListsSnapshot: live.pseudoListsSnapshot, blocklistChanges: nil, privateMessageCount: nil
        )
    }

    private func host(_ view: some View) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = UIHostingController(rootView: view.environment(makeModel(store: InMemoryCredentialStore())))
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    private func favoritesRequests(_ data: FakeDataSource) -> Int {
        data.requests.filter { $0.hasPrefix("favorites:") }.count
    }

    /// The fake session has no cookie, so the MP list itself sends nothing: the request counted here is Favoris'.
    @Test func theRootLoadsFavorisWithoutShowingIt() async throws {
        let data = FakeDataSource()
        let window = try host(Host(environment: environment(data, FakePrivateMessages(), account: "fakeuser-prefetch")))
        defer { window.isHidden = true }
        #expect(await until({ favoritesRequests(data) == 1 }, timeout: .seconds(60)), "\(data.requests)")
        try await Task.sleep(for: .milliseconds(500))
        #expect(favoritesRequests(data) == 1, "\(data.requests)")
    }

    @Test func aLoggedOutRootLoadsNeither() async throws {
        let data = FakeDataSource()
        let messages = FakePrivateMessages()
        let window = try host(Host(environment: environment(data, messages, account: nil)))
        defer { window.isHidden = true }
        #expect(await until({ data.requests.contains("forums") }, timeout: .seconds(60)))
        try await Task.sleep(for: .milliseconds(500))
        #expect(favoritesRequests(data) == 0 && messages.requests.isEmpty, "\(data.requests)")
    }
}
