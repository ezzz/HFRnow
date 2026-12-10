import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

@MainActor
struct FavoritesOptionsModelTests {
    @Test func emptyStoreShowsTheLegacyDefaults() {
        let options = FavoritesOptionsModel(settings: InMemorySettingsStore())
        #expect(options.mode == .flagsAndFavorites)
        #expect(options.groupedByCategory)
        #expect(!options.autoRefresh)
        #expect(!options.showsCollapsedSections)
    }

    @Test func everyChangeIsWrittenUnderItsLegacyKey() {
        let store = InMemorySettingsStore()
        let options = FavoritesOptionsModel(settings: store)
        options.mode = .favoritesOnly
        options.groupedByCategory = false
        options.autoRefresh = true
        options.showsCollapsedSections = true
        #expect(store.rawValue(forKey: "vos_sujets") == .string("1"))
        #expect(store.rawValue(forKey: "sujets_avec_cat") == .bool(false))
        #expect(store.rawValue(forKey: "favorites_auto_refresh") == .bool(true))
        #expect(store.rawValue(forKey: "FavoritesShowCollapsedSections") == .bool(true))
    }

    @Test func creatingTheModelWritesNothing() {
        let store = InMemorySettingsStore()
        _ = FavoritesOptionsModel(settings: store)
        #expect(store.rawValue(forKey: "vos_sujets") == nil)
        #expect(store.rawValue(forKey: "FavoritesShowCollapsedSections") == nil)
    }

    @Test func emptyCategoriesNeedTheFlagsAndFavouritesModeInBothSorts() {
        let options = FavoritesOptionsModel(settings: InMemorySettingsStore())
        options.showsCollapsedSections = true
        #expect(options.showsEmptySections)
        options.groupedByCategory = false
        #expect(options.showsEmptySections)
        options.mode = .favoritesOnly
        #expect(!options.showsEmptySections)
        options.mode = .flagsAndFavorites
        options.showsCollapsedSections = false
        #expect(!options.showsEmptySections)
    }

    @Test func categoriesOnDemandAreMemoryOnlyAndResetWhenTheSortChanges() {
        let store = InMemorySettingsStore()
        let options = FavoritesOptionsModel(settings: store)
        options.groupedByCategory = false
        #expect(!options.layout.groupedByCategory)
        options.toggleCategoriesOnDemand()
        #expect(options.showsCategoriesOnDemand && options.layout.groupedByCategory && options.layout.showsCollapsedSections)
        #expect(store.rawValue(forKey: "sujets_avec_cat") == .bool(false))
        #expect(store.rawValue(forKey: "FavoritesShowCollapsedSections") == nil)
        #expect(options.layout.showsEmptySections)
        options.mode = .favoritesOnly
        #expect(!options.layout.showsEmptySections)
        options.groupedByCategory = true
        #expect(!options.showsCategoriesOnDemand)
        options.groupedByCategory = false
        options.toggleCategoriesOnDemand()
        options.toggleCategoriesOnDemand()
        #expect(!options.layout.groupedByCategory)
    }

    @Test func theToolbarButtonFlipsTheFoldedSectionsSettingUnderTheGroupedSort() {
        let store = InMemorySettingsStore()
        let options = FavoritesOptionsModel(settings: store)
        options.groupedByCategory = true
        options.showsCollapsedSections = false
        #expect(!options.showsAllSections)
        options.toggleShowsAllSections()
        #expect(options.showsAllSections && options.showsCollapsedSections)
        #expect(store.rawValue(forKey: "FavoritesShowCollapsedSections") == .bool(true), "persisted as legacy's setting")
        #expect(!options.showsCategoriesOnDemand)
        options.toggleShowsAllSections()
        #expect(!options.showsAllSections)
    }

    @Test func theToolbarButtonFlipsTheOnDemandCategoriesUnderTheFlatSort() {
        let store = InMemorySettingsStore()
        let options = FavoritesOptionsModel(settings: store)
        options.groupedByCategory = false
        let before = options.showsCollapsedSections
        options.toggleShowsAllSections()
        #expect(options.showsAllSections && options.showsCategoriesOnDemand)
        #expect(options.showsCollapsedSections == before, "the persisted setting is untouched")
        options.toggleShowsAllSections()
        #expect(!options.showsAllSections)
    }

    @Test func aNewModelStartsWithoutTheOnDemandView() {
        #expect(!FavoritesOptionsModel(settings: InMemorySettingsStore()).showsCategoriesOnDemand)
    }

    @Test func settingsChangedElsewhereAreReadAgain() {
        let store = InMemorySettingsStore()
        let options = FavoritesOptionsModel(settings: store)
        store.set(true, for: SettingKey.favoritesAutoRefresh)
        #expect(!options.autoRefresh)
        options.reloadSettings()
        #expect(options.autoRefresh)
    }

    @Test func aFoldedSectionIsKeptAcrossModels() async {
        let layout = InMemorySmallStorePersistence<FavoritesLayoutDocument>()
        let first = favoritesOptions(layout: layout)
        await first.toggleCollapsed("cat:1")
        #expect(first.collapsedSections == ["cat:1"])
        #expect(layout.document?.collapsedSections == ["cat:1"])
        let second = favoritesOptions(layout: layout)
        await second.reload()
        #expect(second.collapsedSections == ["cat:1"])
        await second.toggleCollapsed("cat:1")
        #expect(second.collapsedSections.isEmpty)
        #expect(layout.document?.collapsedSections == [])
    }

    @Test func foldAllAndUnfoldAllTouchOnlyTheSectionsWithTopics() async {
        let layout = InMemorySmallStorePersistence<FavoritesLayoutDocument>()
        let options = favoritesOptions(layout: layout)
        let page = FavoritesPage(sections: [favoriteSection(1, [favoriteTopic(1, category: 1)]), favoriteSection(2, [])])
        #expect(options.hasCollapsibleSections(in: page))
        await options.collapseAll(in: page)
        #expect(options.collapsedSections == ["cat:1"])
        await options.expandAll()
        #expect(options.collapsedSections.isEmpty)
        options.groupedByCategory = false
        #expect(!options.hasCollapsibleSections(in: page))
    }

    @Test func superFavouritesBelongToTheAccountAndSurviveAReload() async {
        let supers = InMemorySmallStorePersistence<SuperFavoritesDocument>()
        let options = favoritesOptions(supers: supers)
        let topic = favoriteTopic(7, category: 1)
        await options.toggleSuperFavorite(topic)
        #expect(options.superFavorites == [TopicID(category: .forum(1), topic: 7)])
        let again = favoritesOptions(supers: supers)
        await again.reload()
        #expect(again.superFavorites == options.superFavorites)
        let other = favoritesOptions(account: "user2", supers: supers)
        await other.reload()
        #expect(other.superFavorites.isEmpty)
        await again.toggleSuperFavorite(topic)
        #expect(again.superFavorites.isEmpty)
    }

    @Test func withoutAnAccountNothingCanBeMarked() async {
        let supers = InMemorySmallStorePersistence<SuperFavoritesDocument>()
        let options = favoritesOptions(account: nil, supers: supers)
        #expect(!options.canMarkSuperFavorites)
        await options.toggleSuperFavorite(favoriteTopic(7))
        #expect(options.superFavorites.isEmpty)
        #expect(supers.document == nil)
    }

    @Test func aRowWithoutTopicIdentityCannotBeMarked() async {
        let options = favoritesOptions()
        await options.toggleSuperFavorite(TopicSummary(title: "x", path: "/x"))
        #expect(options.superFavorites.isEmpty)
    }

    @Test func pruneForgetsSectionsThePageNoLongerHasButNeverOnAnEmptyPage() async {
        let options = favoritesOptions()
        await options.toggleCollapsed("cat:1")
        await options.toggleCollapsed("cat:9")
        await options.prune(to: FavoritesPage())
        #expect(options.collapsedSections == ["cat:1", "cat:9"])
        await options.prune(to: FavoritesPage(sections: [favoriteSection(1, [favoriteTopic(1, category: 1)])]))
        #expect(options.collapsedSections == ["cat:1"])
    }

    @Test func groupsFollowTheOptions() async {
        let options = favoritesOptions()
        let page = FavoritesPage(sections: [
            favoriteSection(1, [favoriteTopic(1, category: 1)]), favoriteSection(2, [favoriteTopic(2, category: 2)])
        ])
        await options.toggleCollapsed("cat:1")
        // The folded category leaves its place and is listed in the bottom group (#1791).
        #expect(options.groups(for: page).map(\.id) == ["cat:2", "folded-categories"])
        #expect(options.groups(for: page).last?.foldedSections.map(\.id) == ["cat:1"])
        options.showsCollapsedSections = true
        #expect(options.groups(for: page).map(\.id) == ["cat:1", "cat:2"])
    }
}

/// A persistence whose writes are refused.
private struct RefusingPersistence<Document: SmallStoreDocument>: SmallStorePersistence {
    struct Refused: Error {}
    func load() throws -> Document? { nil }
    func save(_ document: Document) throws { throw Refused() }
    func quarantineUnreadableData() throws {}
}

@MainActor
struct FavoritesOptionsModelFailureTests {
    @Test func aRefusedWriteLeavesTheStateAndIsReportedUntilAWriteWorks() async {
        let options = FavoritesOptionsModel(
            settings: InMemorySettingsStore(),
            stores: FavoritesStores(
                layout: FavoritesLayoutStore(persistence: RefusingPersistence()),
                superFavorites: SuperFavoritesStore(persistence: RefusingPersistence()), account: "user1"
            )
        )
        await options.toggleCollapsed("cat:1")
        #expect(options.collapsedSections.isEmpty)
        #expect(options.storeProblem != nil)
        await options.reload()
        #expect(options.storeProblem != nil)
        await options.toggleSuperFavorite(favoriteTopic(1))
        #expect(options.superFavorites.isEmpty)
    }

    /// #1182: stores from a newer build cannot be read; « Repartir de zéro », once confirmed, sets both aside and the folds and
    /// super-favourites work again. A store that reads fine is left as it is.
    @Test func discardingUnreadableStoresMakesThemWritable() async {
        let layout = InMemorySmallStorePersistence(FavoritesLayoutDocument(version: FavoritesLayoutDocument.currentVersion + 1))
        let supers = InMemorySmallStorePersistence(SuperFavoritesDocument(version: SuperFavoritesDocument.currentVersion + 1))
        let options = FavoritesOptionsModel(
            settings: InMemorySettingsStore(),
            stores: FavoritesStores(
                layout: FavoritesLayoutStore(persistence: layout), superFavorites: SuperFavoritesStore(persistence: supers),
                account: "user1"
            )
        )
        await options.reload()
        #expect(options.canDiscardUnreadable && options.storeProblem != nil)
        await options.toggleCollapsed("cat:2") // refused: a write problem too
        await options.discardUnreadable()
        #expect(!options.canDiscardUnreadable && options.storeProblem == nil)
        await options.toggleCollapsed("cat:1")
        await options.toggleSuperFavorite(favoriteTopic(1))
        #expect(options.collapsedSections == ["cat:1"] && options.superFavorites.count == 1)
        #expect(layout.document?.collapsedSections == ["cat:1"])
    }

    @Test func unfoldAllNeverFoldsASectionAgain() async {
        let options = favoritesOptions()
        await options.toggleCollapsed("cat:1")
        await options.toggleCollapsed("cat:2")
        await options.expandAll()
        await options.expandAll()
        #expect(options.collapsedSections.isEmpty)
    }

    @Test func foldAllHasNothingToDoWhenEverythingIsFoldedOrFlat() async {
        let options = favoritesOptions()
        let page = FavoritesPage(sections: [favoriteSection(1, [favoriteTopic(1, category: 1)])])
        #expect(options.canCollapseMore(in: page))
        await options.collapseAll(in: page)
        #expect(!options.canCollapseMore(in: page))
        options.groupedByCategory = false
        #expect(!options.canCollapseMore(in: page))
    }
}
