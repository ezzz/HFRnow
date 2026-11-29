import Foundation
import HFRClient
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// #869: the favourite and super-favourite swipes of the search results, through the topic lists' own flag mechanism.
@MainActor
struct SearchFlagSwipeTests {
    private func model(writer: FakeFlagWriter?, supers: FavoritesOptionsModel? = favoritesOptions()) -> ForumSearchModel {
        ForumSearchModel(
            source: FakeSearchSource(), flagActions: writer.map { TopicFlagActions(writer: $0) }, superFavorites: supers
        )
    }

    /// The four transitions on one result: add, remove, then the super favourite on and off; each label follows the state.
    @Test func theFourTransitionsFollowTheResultsState() async throws {
        let writer = FakeFlagWriter()
        let row = flaggedTopic(1, pages: 4, flag: nil)
        let id = try #require(row.topicID)
        let flags = model(writer: writer).rowFlags
        #expect(flags.canAddFavorite(row) && !flags.canRemoveFlag(row))
        await flags.addFavorite(row)
        #expect(writer.addedFromList == [ListAddition(topic: id, page: 4)])
        #expect(flags.isFavorite(row) && flags.removeFlagTitle(row) == "Retirer des favoris" && !flags.canAddFavorite(row))
        await flags.removeFlag(row)
        #expect(writer.removed == [id])
        #expect(!flags.isFavorite(row) && flags.canAddFavorite(row) && !flags.canRemoveFlag(row))
        #expect(flags.superFavoriteTitle(row) == "Ajouter aux super favoris")
        await flags.toggleSuperFavorite(row)
        #expect(flags.superFavoriteTitle(row) == "Retirer des super favoris")
        await flags.toggleSuperFavorite(row)
        #expect(flags.superFavoriteTitle(row) == "Ajouter aux super favoris")
        #expect(writer.addedFromList.count == 1 && writer.removed.count == 1)
    }

    @Test func aResultHFRMarksAsFavouriteOffersTheRemovalNotTheAdd() {
        let row = flaggedTopic(2, flag: .yellow)
        let flags = model(writer: FakeFlagWriter()).rowFlags
        #expect(!flags.canAddFavorite(row) && flags.canRemoveFlag(row) && flags.removeFlagTitle(row) == "Retirer des favoris")
    }

    @Test func loggedOutResultsOfferNoFlagWriteButStillTheSuperFavourite() {
        let row = flaggedTopic(3, flag: nil)
        let flags = model(writer: nil).rowFlags
        #expect(!flags.canAddFavorite(row) && !flags.canRemoveFlag(row))
        #expect(flags.canToggleSuperFavorite(row))
    }

    /// A refused addition changes nothing, says why, and sends nothing a second time.
    @Test func aFailedAdditionKeepsTheResultAsItWasAndSaysWhy() async {
        let writer = FakeFlagWriter()
        writer.listAddHandler = { (_: TopicID, _: Int) async throws(TopicFlagError) -> TopicFlagResult in throw .favoriteLinkMissing }
        let row = flaggedTopic(4, flag: nil)
        let flags = model(writer: writer).rowFlags
        await flags.addFavorite(row)
        #expect(!flags.isFavorite(row) && flags.canAddFavorite(row))
        #expect(flags.actionFailure != nil && flags.actionFailureKind == .favoriteAddition)
        #expect(writer.addedFromList.count == 1)
    }

    /// What HFR confirmed stays across a new search: a result row carries no flag state of its own to say otherwise.
    @Test func aConfirmedAdditionSurvivesANewSearch() async {
        let row = flaggedTopic(5, flag: nil)
        let search = model(writer: FakeFlagWriter())
        await search.rowFlags.addFavorite(row)
        search.text = "mot"
        await search.search()
        #expect(search.rowFlags.isFavorite(row))
    }
}
