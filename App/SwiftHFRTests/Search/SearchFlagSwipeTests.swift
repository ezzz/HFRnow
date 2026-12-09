import Foundation
import HFRClient
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// #869, #1691: the favourite and super-favourite actions of the search results (the swipe holds the favourite only), through
/// the topic lists' own flag mechanism.
@MainActor
struct SearchFlagSwipeTests {
    private func model(writer: FakeFlagWriter?, supers: FavoritesOptionsModel? = favoritesOptions()) -> ForumSearchModel {
        ForumSearchModel(
            source: FakeSearchSource(), flagActions: writer.map { TopicFlagActions(writer: $0) }, superFavorites: supers
        )
    }

    /// The search runs without cookies, so no result says whether it is a favourite: a result offers no favourite add and no
    /// removal, whatever its flag, only the super favourite.
    @Test(arguments: [nil, TopicFlag.yellow, .blue] as [TopicFlag?])
    func aResultOffersOnlyTheSuperFavourite(flag: TopicFlag?) {
        let row = flaggedTopic(2, flag: flag)
        let flags = model(writer: FakeFlagWriter()).rowFlags
        #expect(!flags.canAddFavorite(row) && !flags.canRemoveFlag(row) && !flags.menuOffersRemove(row))
        #expect(flags.canToggleSuperFavorite(row))
    }

    /// Nothing reaches HFR from a result, even when asked directly.
    @Test func noFavouriteWriteIsEverSentFromAResult() async {
        let writer = FakeFlagWriter()
        let row = flaggedTopic(1, pages: 4, flag: nil)
        let flags = model(writer: writer).rowFlags
        await flags.addFavorite(row)
        await flags.removeFlag(row)
        #expect(writer.addedFromList.isEmpty && writer.removed.isEmpty && writer.added.isEmpty)
    }

    /// The super favourite on and off, its label following the state (local, nothing sent to HFR).
    @Test func theSuperFavouriteTogglesAndItsLabelFollows() async {
        let writer = FakeFlagWriter()
        let row = flaggedTopic(3, flag: nil)
        let flags = model(writer: writer).rowFlags
        #expect(flags.superFavoriteTitle(row) == "Ajouter aux super favoris")
        await flags.toggleSuperFavorite(row)
        #expect(flags.superFavoriteTitle(row) == "Retirer des super favoris")
        await flags.toggleSuperFavorite(row)
        #expect(flags.superFavoriteTitle(row) == "Ajouter aux super favoris")
        #expect(writer.addedFromList.isEmpty && writer.removed.isEmpty)
    }

    @Test func loggedOutResultsStillOfferTheSuperFavourite() {
        let flags = model(writer: nil).rowFlags
        #expect(flags.canToggleSuperFavorite(flaggedTopic(4, flag: nil)))
    }
}
