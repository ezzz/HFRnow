import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

@MainActor
struct TopicFilterTests {
    private func model(
        _ source: TopicSource = .forum(.forum(13), title: "Discussions"), fake: FakeDataSource, filter: TopicFilterModel?,
        loggedIn: Bool = true
    ) -> TopicListModel {
        TopicListModel(source: source, dataSource: fake, isLoggedIn: { loggedIn }, topicFilter: filter)
    }

    @Test func theChoiceIsPersistedUnderTheLegacyKeyAndSharedByEveryList() {
        let store = InMemorySettingsStore()
        let first = TopicFilterModel(settings: store)
        #expect(first.flag == .all)
        first.flag = .tracked
        #expect(TopicFilterModel(settings: store).flag == .tracked)
        #expect(store.rawValue(forKey: "HFRswiftGlobalTopicListFlag") == .int(2))
    }

    @Test func aPersistedChoiceIsAskedFromHFRAtTheFirstLoad() async {
        let fake = FakeDataSource()
        let filter = TopicFilterModel(settings: InMemorySettingsStore([SettingKey.topicListFlag.key: .int(1)]))
        let list = model(fake: fake, filter: filter)
        await list.loadIfNeeded()
        #expect(fake.requests == ["topics:13:1:owntopic=3"])
        #expect(list.loadedFilter == .favorites)
    }

    @Test(arguments: [(TopicListFlag.favorites, 3), (.tracked, 1), (.read, 2)])
    func changingTheChoiceReloadsPageOneWithItsOwntopic(flag: TopicListFlag, owntopic: Int) async {
        let fake = FakeDataSource()
        let filter = TopicFilterModel(settings: InMemorySettingsStore())
        let list = model(fake: fake, filter: filter)
        await list.loadIfNeeded()
        await list.goToNextPage()
        filter.flag = flag
        await list.onAppear()
        #expect(fake.requests == ["topics:13:1", "topics:13:2", "topics:13:1:owntopic=\(owntopic)"])
        #expect(list.currentPage == 1)
    }

    @Test func aListThatStillMatchesTheChoiceIsNotReloaded() async {
        let fake = FakeDataSource()
        let list = model(fake: fake, filter: TopicFilterModel(settings: InMemorySettingsStore()))
        await list.loadIfNeeded()
        await list.onAppear()
        #expect(fake.requests == ["topics:13:1"])
    }

    @Test func loggedOutAsksForAllAndOffersNoFilter() async {
        let fake = FakeDataSource()
        let filter = TopicFilterModel(settings: InMemorySettingsStore([SettingKey.topicListFlag.key: .int(3)]))
        let list = model(fake: fake, filter: filter, loggedIn: false)
        await list.loadIfNeeded()
        #expect(fake.requests == ["topics:13:1"])
        #expect(!list.offersFilter)
        // Only Favoris, Suivis and Lus are disabled; the stored choice is kept for the next login.
        #expect(filter.flag == .read)
    }

    // R06 and R603d: a sub-forum's own page names its `subcat` in the "new topic" link; the category page does not (R09).
    private static let subforum = TopicSource.subforum(path: "/hfr/Hardware/minipc/liste_sujet-1.htm", title: "Mini PC")
    nonisolated private static let newTopicWithSubcat = "/message.php?config=hfr.inc&cat=13&sond=0&p=1&subcat=432&dest=&subcatgroup=0"

    private func subforumFake(newTopicPath: String? = newTopicWithSubcat) -> FakeDataSource {
        let fake = FakeDataSource()
        fake.pathHandler = { _, page in
            var list = topicPage(page: page)
            list.newTopicPath = newTopicPath
            return list
        }
        return fake
    }

    @Test func aSubforumIsFilteredWithTheSubcatItsPageNames() async {
        let fake = subforumFake()
        let filter = TopicFilterModel(settings: InMemorySettingsStore([SettingKey.topicListFlag.key: .int(1)]))
        let list = model(Self.subforum, fake: fake, filter: filter)
        await list.loadIfNeeded()
        // The first page is the sub-forum's own, which tells the id; the choice is then asked with it.
        #expect(fake.requests == ["path:/hfr/Hardware/minipc/liste_sujet-1.htm:1", "topics:13:1:subcat=432:owntopic=3"])
        #expect(list.offersFilter)
        #expect(list.loadedFilter == .favorites)
    }

    /// #1393: the first load of a sub-forum sets its `subcat`, which moves `wantedFilter` (the view's task id) while the load's own
    /// tail already asks for the stored filter: the view's `onAppear` must not ask a third time (a cancelled GET).
    @Test func aSubforumOpenedWithAStoredFilterAsksTwiceNotThrice() async {
        actor Gate {
            private var open = false
            private var waiting: [CheckedContinuation<Void, Never>] = []
            func wait() async { if !open { await withCheckedContinuation { waiting.append($0) } } }
            func release() { open = true; waiting.forEach { $0.resume() }; waiting = [] }
        }
        let gate = Gate()
        let fake = subforumFake()
        fake.topicHandler = { _, page in
            await gate.wait()
            var list = topicPage(page: page)
            list.newTopicPath = Self.newTopicWithSubcat
            return list
        }
        let filter = TopicFilterModel(settings: InMemorySettingsStore([SettingKey.topicListFlag.key: .int(1)]))
        let list = model(Self.subforum, fake: fake, filter: filter)
        let first = Task { await list.loadIfNeeded() }
        // The sub-forum's own page applied: `subcat` known, the stored filter wanted, its load started and held by the gate.
        for _ in 0..<1000 where list.wantedFilter != .favorites { await Task.yield() }
        #expect(list.wantedFilter == .favorites)
        // What `.task(id: model.wantedFilter)` runs when that id changes.
        let again = Task { await list.onAppear() }
        await Task.yield()
        await gate.release()
        await first.value
        await again.value
        #expect(fake.requests == ["path:/hfr/Hardware/minipc/liste_sujet-1.htm:1", "topics:13:1:subcat=432:owntopic=3"])
        #expect(list.loadedFilter == .favorites)
    }

    @Test func aSubforumChoiceReloadsAndPagesWithItsSubcat() async {
        let fake = subforumFake()
        fake.topicHandler = { _, page in
            var list = topicPage(page: page)
            list.newTopicPath = Self.newTopicWithSubcat
            return list
        }
        let filter = TopicFilterModel(settings: InMemorySettingsStore())
        let list = model(Self.subforum, fake: fake, filter: filter)
        await list.loadIfNeeded()
        filter.flag = .read
        await list.onAppear()
        await list.goToNextPage()
        filter.flag = .all
        await list.onAppear()
        #expect(fake.requests == [
            "path:/hfr/Hardware/minipc/liste_sujet-1.htm:1", "topics:13:1:subcat=432:owntopic=2",
            "topics:13:2:subcat=432:owntopic=2", "path:/hfr/Hardware/minipc/liste_sujet-1.htm:1"
        ])
    }

    @Test func aSubforumWhosePageNamesNoSubcatOffersNoFilter() async {
        let fake = subforumFake(newTopicPath: "/hfr/Hardware/nouveau_sujet.htm")
        let filter = TopicFilterModel(settings: InMemorySettingsStore([SettingKey.topicListFlag.key: .int(1)]))
        let list = model(Self.subforum, fake: fake, filter: filter)
        await list.loadIfNeeded()
        #expect(fake.requests == ["path:/hfr/Hardware/minipc/liste_sujet-1.htm:1"])
        #expect(!list.offersFilter)
    }

    @Test func aSubforumLoggedOutStaysOnAll() async {
        let fake = subforumFake()
        let filter = TopicFilterModel(settings: InMemorySettingsStore([SettingKey.topicListFlag.key: .int(1)]))
        let list = model(Self.subforum, fake: fake, filter: filter, loggedIn: false)
        await list.loadIfNeeded()
        #expect(fake.requests == ["path:/hfr/Hardware/minipc/liste_sujet-1.htm:1"])
        #expect(!list.offersFilter)
        #expect(filter.flag == .favorites)
    }

    @Test func aFilteredListShowsEveryRowAsFlagged() async {
        let fake = FakeDataSource()
        let filter = TopicFilterModel(settings: InMemorySettingsStore([SettingKey.topicListFlag.key: .int(2)]))
        let list = model(fake: fake, filter: filter)
        await list.loadIfNeeded()
        // Legacy `topicHasFlag`: with a filter on, every row is a flagged one (`MainWindow.swift:444-449` @ 2440d79).
        #expect(list.hasFlag(topicSummary(10)))
        let plain = model(fake: fake, filter: nil)
        await plain.loadIfNeeded()
        #expect(!plain.hasFlag(topicSummary(10)))
    }

    @Test func theFavouritesTabHasNoFilter() async {
        let fake = FakeDataSource()
        let filter = TopicFilterModel(settings: InMemorySettingsStore())
        let list = TopicListModel(source: .favorites, dataSource: fake, isLoggedIn: { true }, topicFilter: filter)
        #expect(!list.offersFilter)
    }

    // Favoris: a category title opens that category with the list's own filter (legacy `headerTitleView`,
    // `Favorites.swift:344-372` @ 87fe0d1c; HFR's own header link carries the page's `owntopic`, R10 and P03c).
    private func favoritesNavigation(_ fake: FakeDataSource, filter: TopicFilterModel) -> NavigationModel {
        NavigationModel(
            dataSource: fake, sessionIsLoggedIn: { true }, startupSource: .favorites,
            favorites: FavoritesOptionsModel(settings: InMemorySettingsStore()),
            topicFilter: filter
        )
    }

    @Test func aSectionTitleOpensItsCategoryAndAGroupWithoutAnIdOpensNothing() {
        let page = FavoritesPage(sections: [
            FavoriteSection(
                forum: ForumLink(title: "Discussions", path: "/hfr/Discussions/liste_sujet-1.htm"), categoryID: .forum(13),
                topics: [topicSummary(1)]
            ),
            FavoriteSection(forum: ForumLink(title: "Sans id", path: "/hfr/X/liste_sujet-1.htm"), topics: [topicSummary(2)])
        ])
        let content = TopicListContent(favorites: page, isLoggedIn: true)
        #expect(content.groups.map(\.opens) == [.forum(.forum(13), title: "Discussions"), nil])
        #expect(TopicListContent(page: topicPage(page: 1), isLoggedIn: true).groups.first?.opens == nil)
    }

    // Legacy opens the category on Favoris whatever the Favoris tab's mode (`Favorites.swift:357` @ 87fe0d1c; operator decision).
    @Test func openingACategoryFromFavorisAsksForItsFavourites() async {
        let fake = FakeDataSource()
        let filter = TopicFilterModel(settings: InMemorySettingsStore([SettingKey.topicListFlag.key: .int(2)]))
        let navigation = favoritesNavigation(fake, filter: filter)
        let category = TopicSource.forum(.forum(13), title: "Discussions")
        navigation.openCategory(category)
        #expect(navigation.openedCategory == category)
        #expect(filter.flag == .favorites)
        let list = navigation.topicList(for: category)
        await list.loadIfNeeded()
        #expect(fake.requests == ["topics:13:1:owntopic=3"])
        // Back in Favoris the selection is untouched: the category was pushed, not selected.
        #expect(navigation.selectedSource == .favorites)
    }

    @Test func aFilterChosenWhilePageOneLoadsIsNotLost() async {
        let gate = AsyncGate()
        let fake = FakeDataSource()
        fake.topicHandler = { _, page in
            if page == 1 { await gate.wait() }
            return topicPage(page: page)
        }
        let filter = TopicFilterModel(settings: InMemorySettingsStore())
        let list = model(fake: fake, filter: filter)
        let first = Task { await list.loadIfNeeded() }
        while fake.requests.isEmpty { await Task.yield() }
        filter.flag = .favorites
        await gate.open()
        await first.value
        // No onAppear: the load itself notices the choice made while it ran.
        #expect(fake.requests.last == "topics:13:1:owntopic=3")
        #expect(list.loadedFilter == .favorites)
    }

    @Test func aDoubleNextPageRequestsOnePage() async {
        let gate = AsyncGate()
        let fake = FakeDataSource()
        // A sign-in read that suspends, as the real one does: a second tap must not start a second load during it.
        let list = TopicListModel(
            source: .forum(.forum(13), title: "Discussions"), dataSource: fake,
            isLoggedIn: { await Task.yield(); return true }, topicFilter: nil
        )
        await list.loadIfNeeded()
        fake.topicHandler = { _, page in
            await gate.wait()
            return topicPage(page: page)
        }
        // Both taps start before anything yields, so the second one meets a first that has not reached the network yet.
        let one = Task { await list.goToNextPage() }
        let two = Task { await list.goToNextPage() }
        while fake.requests.count < 2 { await Task.yield() }
        for _ in 0..<20 { await Task.yield() }
        await gate.open()
        await one.value
        await two.value
        #expect(fake.requests.filter { $0 == "topics:13:2" }.count == 1)
    }
}
