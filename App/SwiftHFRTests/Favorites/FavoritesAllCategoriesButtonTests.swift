import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing

/// The Favoris top bar's legacy button and the unread rule of its rows; « Non lus seulement » and its key are gone (#1936).
@MainActor
struct FavoritesAllCategoriesButtonTests {
    /// A row whose flag link leads `behind` pages before the end of the topic; 0 = the flag is on the last page, which is still a
    /// flag link to new posts and so unread (#1827).
    private func favorite(_ number: Int, category: Int, behind: Int, day: Int) -> TopicSummary {
        var topic = favoriteTopic(number, category: category, day: day)
        topic.pageCount = 5
        topic.flagPath = "/f\(number)"
        topic.currentPage = 5 - behind
        return topic
    }

    /// A favourite with no flag link: legacy marks it viewed (`Favorite.m:166-172` @ 87fe0d1c), so it is read.
    private func caughtUp(_ number: Int, category: Int, day: Int) -> TopicSummary {
        favoriteTopic(number, category: category, day: day)
    }

    private func page() -> FavoritesPage {
        FavoritesPage(sections: [
            favoriteSection(1, [favorite(1, category: 1, behind: 2, day: 1), caughtUp(2, category: 1, day: 5)]),
            favoriteSection(2, [caughtUp(4, category: 2, day: 2)]),
            favoriteSection(3, [favorite(3, category: 3, behind: 1, day: 3)])
        ])
    }

    @Test func aRowIsUnreadWhenItHasAFlagLinkToNewPosts() {
        #expect(FavoritesPresentation.isUnread(favorite(1, category: 1, behind: 2, day: 1)))
        #expect(!FavoritesPresentation.isUnread(caughtUp(1, category: 1, day: 1)), "a row without a flag link is viewed")
    }

    /// #1827 (option A): the unread rule follows the row's weight, a row flagged on its last page included.
    @Test func aFlagOnTheLastPageIsUnreadLikeItsBoldRow() {
        let lastPage = favorite(1, category: 1, behind: 0, day: 1)
        #expect(TopicRowCues.unreadPages(lastPage) == nil, "no capsule: no page is behind")
        #expect(LegacyTopicRowView.titleWeight(for: lastPage, markedRead: false) == .semibold)
        #expect(FavoritesPresentation.isUnread(lastPage))
        for topic in [favorite(1, category: 1, behind: 2, day: 1), caughtUp(2, category: 1, day: 1)] {
            let bold = LegacyTopicRowView.titleWeight(for: topic, markedRead: false) == .semibold
            #expect(FavoritesPresentation.isUnread(topic) == bold, "the rule and the weight agree")
        }
    }

    @Test func theAllCategoriesButtonShowsLegacysStatesAndLabels() {
        let off = FavoritesAllCategoriesButton.Content.make(groupedByCategory: true, showsAll: false)
        #expect(off.title == "Afficher les catégories" && off.symbol == "list.bullet.circle")
        #expect(off.accessibilityLabel == "Afficher les sections repliées")
        let shown = FavoritesAllCategoriesButton.Content.make(groupedByCategory: true, showsAll: true)
        #expect(shown.symbol == "list.bullet.circle.fill" && shown.accessibilityLabel == "Masquer les sections repliées")
        let flatOff = FavoritesAllCategoriesButton.Content.make(groupedByCategory: false, showsAll: false)
        let flatOn = FavoritesAllCategoriesButton.Content.make(groupedByCategory: false, showsAll: true)
        #expect(flatOff.accessibilityLabel == "Afficher toutes les catégories")
        #expect(flatOn.accessibilityLabel == "Masquer les catégories")
    }

    /// The long-press « Tout replier » folds every section holding a row, read or not, as legacy's `collapsibleSectionIDs`
    /// (`Favorites.swift:596` @ 87fe0d1c).
    @Test func foldAllTouchesEverySectionWithARow() {
        #expect(FavoritesPresentation.collapsibleSectionIDs(of: page(), superFavorites: []) == ["cat:1", "cat:2", "cat:3"])
        let options = FavoritesOptionsModel(settings: InMemorySettingsStore())
        #expect(options.hasCollapsibleSections(in: page()))
        #expect(options.canCollapseMore(in: page()))
    }

    /// #1936: a `favorites_unread_only` an earlier build stored is ignored: every row shows, nothing is written back.
    @Test func theRemovedUnreadOnlyKeyIsIgnored() {
        let store = InMemorySettingsStore(["favorites_unread_only": .bool(true)])
        let options = FavoritesOptionsModel(settings: store)
        #expect(options.groups(for: page()).map(\.id) == ["cat:1", "cat:2", "cat:3"])
        #expect(options.groups(for: page()).map(\.topics.count) == [2, 1, 1])
        options.reloadSettings()
        #expect(options.groups(for: page()).count == 3)
        #expect(store.rawValue(forKey: "favorites_unread_only") == .bool(true), "left as it was, never read")
    }
}
