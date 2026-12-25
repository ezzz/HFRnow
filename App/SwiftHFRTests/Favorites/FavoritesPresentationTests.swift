import HFRModels
@testable import SwiftHFR
import Testing

struct FavoritesPresentationTests {
    private let grouped = FavoritesLayoutOptions(groupedByCategory: true, showsCollapsedSections: false, showsEmptySections: false)

    private func page() -> FavoritesPage {
        FavoritesPage(sections: [
            favoriteSection(1, [favoriteTopic(1, category: 1, day: 1), favoriteTopic(2, category: 1, day: 5)]),
            favoriteSection(2, []),
            favoriteSection(3, [favoriteTopic(3, category: 3, day: 3)])
        ])
    }

    @Test func categoriesOnDemandGroupAFlatListAndShowEveryFoldedSection() {
        let flat = FavoritesLayoutOptions(groupedByCategory: false, showsCollapsedSections: false, showsEmptySections: false)
        let onDemand = FavoritesPresentation.effectiveLayout(of: flat, categoriesOnDemand: true, emptySectionsAllowed: false)
        #expect(onDemand.groupedByCategory && onDemand.showsCollapsedSections)
        #expect(FavoritesPresentation.effectiveLayout(of: flat, categoriesOnDemand: false, emptySectionsAllowed: true) == flat)
        let groups = FavoritesPresentation.groups(of: page(), options: onDemand, collapsed: ["cat:1"])
        #expect(ids(groups) == ["cat:1", "cat:3"])
    }

    @Test func categoriesOnDemandListEmptyCategoriesOnlyWhereTheListKindAllowsIt() {
        let flat = FavoritesLayoutOptions(groupedByCategory: false, showsCollapsedSections: false, showsEmptySections: false)
        let allowed = FavoritesPresentation.effectiveLayout(of: flat, categoriesOnDemand: true, emptySectionsAllowed: true)
        let refused = FavoritesPresentation.effectiveLayout(of: flat, categoriesOnDemand: true, emptySectionsAllowed: false)
        let withEmpty = FavoritesPresentation.groups(of: page(), options: allowed, collapsed: [])
        let without = FavoritesPresentation.groups(of: page(), options: refused, collapsed: [])
        #expect(ids(withEmpty) == ["cat:1", "cat:2", "cat:3"])
        #expect(ids(without) == ["cat:1", "cat:3"])
    }

    @Test func categoriesOnDemandChangeNothingInTheGroupedSort() {
        #expect(FavoritesPresentation.effectiveLayout(of: grouped, categoriesOnDemand: true, emptySectionsAllowed: true) == grouped)
    }

    private func ids(_ groups: [TopicGroup]) -> [String] { groups.map(\.id) }

    @Test func groupedKeepsPageOrderAndDropsEmptyCategories() {
        let groups = FavoritesPresentation.groups(of: page(), options: grouped, collapsed: [])
        #expect(ids(groups) == ["cat:1", "cat:3"])
        #expect(groups.map(\.topics.count) == [2, 1])
        #expect(groups.allSatisfy { $0.isCollapsible && !$0.isCollapsed })
    }

    @Test func emptyCategoriesShowWhenAsked() {
        var options = grouped
        options.showsEmptySections = true
        let groups = FavoritesPresentation.groups(of: page(), options: options, collapsed: [])
        #expect(ids(groups) == ["cat:1", "cat:2", "cat:3"])
        #expect(groups[1].isCollapsible == false)
    }

    @Test func aCollapsedSectionIsHiddenUnlessCollapsedSectionsShow() {
        let hidden = FavoritesPresentation.groups(of: page(), options: grouped, collapsed: ["cat:1"])
        #expect(ids(hidden) == ["cat:3"])
        var options = grouped
        options.showsCollapsedSections = true
        let shown = FavoritesPresentation.groups(of: page(), options: options, collapsed: ["cat:1"])
        #expect(ids(shown) == ["cat:1", "cat:3"])
        #expect(shown[0].isCollapsed)
        #expect(shown[0].topics.count == 2)
        #expect(!shown[1].isCollapsed)
    }

    /// #1859 (#1801 reverted): folding every category, or some, leaves nothing in their place and adds no group at the bottom;
    /// the categories left open keep their order.
    @Test func foldedCategoriesLeaveNoBottomGroup() {
        let all = FavoritesPresentation.groups(of: page(), options: grouped, collapsed: ["cat:1", "cat:3"])
        #expect(all.isEmpty)
        let partly = FavoritesPresentation.groups(of: page(), options: grouped, collapsed: ["cat:1"])
        #expect(ids(partly) == ["cat:3"])
    }

    @Test func aCollapsedEmptyCategoryIsNotFoldedWhenShown() {
        var options = grouped
        options.showsCollapsedSections = true
        options.showsEmptySections = true
        let groups = FavoritesPresentation.groups(of: page(), options: options, collapsed: ["cat:2"])
        #expect(groups.first { $0.id == "cat:2" }?.isCollapsed == false)
    }

    @Test func flatListsEveryTopicByLastPostAndIgnoresFolding() {
        var options = grouped
        options.groupedByCategory = false
        let groups = FavoritesPresentation.groups(of: page(), options: options, collapsed: ["cat:1"])
        #expect(ids(groups) == ["topics"])
        #expect(groups[0].title == nil)
        #expect(groups[0].topics.map(\.title) == ["Sujet 2", "Sujet 3", "Sujet 1"])
        #expect(FavoritesPresentation.groups(of: FavoritesPage(), options: options, collapsed: []).isEmpty)
    }

    /// Legacy `collapsibleSectionIDs` (`Favorites.swift:596-598` @ 87fe0d1c).
    @Test func foldableSectionsAreThoseWithATopic() {
        #expect(FavoritesPresentation.collapsibleSectionIDs(of: page()) == ["cat:1", "cat:3"])
    }

    @Test func aSuperFavouriteIsKnownByItsCategoryAndNumber() {
        let supers: Set<TopicID> = [TopicID(category: .forum(1), topic: 1)]
        #expect(FavoritesPresentation.isSuper(favoriteTopic(1, category: 1), in: supers))
        #expect(!FavoritesPresentation.isSuper(favoriteTopic(1, category: 99), in: supers), "the same number in another category")
    }
}
