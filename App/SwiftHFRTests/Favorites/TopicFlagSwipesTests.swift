import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import Testing

/// The removal of a row's flag in every list, and the super favourite of the Favoris lists (#869, #2053).
@MainActor
struct TopicFlagSwipesTests {
    /// The list kinds of the trailing swipe: a category (« Tous »), Drapeaux, Favoris.
    enum Kind: CaseIterable, Sendable {
        case forum, flagged, favorites

        var source: TopicSource {
            switch self {
            case .forum: .forum(.forum(13), title: "Discussions")
            case .flagged: .flagged
            case .favorites: .favorites
            }
        }
    }

    private func list(
        _ kind: Kind, _ topics: [TopicSummary], options: FavoritesOptionsModel? = favoritesOptions(),
        writer: FakeFlagWriter? = FakeFlagWriter()
    ) async -> TopicListModel {
        let data = FakeDataSource()
        data.topicHandler = { _, _ in TopicListPage(topics: topics, navigation: PageNavigation(current: 1, last: 1)) }
        data.favoritesHandler = { _ in FavoritesPage(sections: [favoriteSection(13, topics)]) }
        let model = TopicListModel(
            source: kind.source, dataSource: data, isLoggedIn: { true }, favorites: options,
            flagActions: writer.map { TopicFlagActions(writer: $0) }
        )
        await model.onAppear()
        return model
    }

    // MARK: - Favourite

    /// A swipe sends one removal, confirmed by HFR; the row then is flagged no more and offers no removal.
    @Test(arguments: Kind.allCases)
    func supprimerSendsOneWriteAndIsNoLongerOffered(kind: Kind) async throws {
        let writer = FakeFlagWriter()
        let favourite = flaggedTopic(1, flag: .yellow)
        let id = try #require(favourite.topicID)
        let model = await list(kind, [favourite], writer: writer)
        await model.removeFlag(favourite)
        #expect(writer.removed == [id])
        #expect(writer.added.isEmpty)
        #expect(!model.hasFlag(favourite) && !model.canRemoveFlag(favourite))
        #expect(model.actionFailure == nil)
    }

    @Test(arguments: Kind.allCases)
    func aRefusedRemovalKeepsTheFavouriteAndSaysWhy(kind: Kind) async {
        let writer = FakeFlagWriter()
        writer.removeHandler = { (_: TopicID) async throws(TopicFlagError) -> TopicFlagResult in throw .notLoggedIn }
        let favourite = flaggedTopic(1, flag: .yellow)
        let model = await list(kind, [favourite], writer: writer)
        await model.removeFlag(favourite)
        #expect(writer.removed.count == 1)
        #expect(model.hasFlag(favourite) && model.canRemoveFlag(favourite))
        #expect(model.actionFailure == TopicFlagActions.reason(for: .notLoggedIn))
    }

    // MARK: - Super favourite

    /// The Favoris lists alone (`Favorites.swift:1150-1159` @ 87fe0d1c); a category list has none (`MainWindow.swift:640-660`), even given
    /// the options (#2053).
    @Test(arguments: Kind.allCases)
    func theSuperFavouriteIsOfferedInFavorisOnly(kind: Kind) async throws {
        let supers = InMemorySmallStorePersistence<SuperFavoritesDocument>()
        let row = flaggedTopic(1, flag: nil)
        let id = try #require(row.topicID)
        let model = await list(kind, [row], options: favoritesOptions(supers: supers))
        let inFavoris = kind != .forum
        #expect(model.canToggleSuperFavorite(row) == inFavoris)
        await model.toggleSuperFavorite(row)
        #expect(model.isSuperFavorite(row) == inFavoris && model.flagState(row).isSuper == inFavoris)
        #expect((supers.document?.accounts.values.flatMap { $0 }.map(\.topic) ?? []) == (inFavoris ? [id] : []))
        await model.toggleSuperFavorite(row)
        #expect(!model.isSuperFavorite(row))
        #expect(supers.document?.accounts.isEmpty != false)
        #expect(model.actionFailure == nil)
    }

    /// The app's own wiring: the Favoris tab's lists have the root's options, the Catégories tab's none.
    @Test func theRootGivesTheSuperFavouritesToFavorisAlone() throws {
        let root = RootModel(environment: AppEnvironment.make(session: HFRSession(), accountName: nil), store: InMemorySettingsStore())
        let options = try #require(root.favoriteOptions)
        #expect(root.categories.topicList(for: Kind.forum.source).favorites == nil)
        #expect(root.favorites.topicList(for: .favorites).favorites === options)
        #expect(root.favorites.topicList(for: Kind.forum.source).favorites == nil, "a category pushed from Favoris")
    }

    @Test(arguments: [Kind.flagged, .favorites])
    func noSuperFavouriteLoggedOutNorWithoutATopicNumber(kind: Kind) async {
        var numberless = flaggedTopic(2, flag: nil)
        numberless.topicID = nil
        let row = flaggedTopic(1, flag: nil)
        let loggedOut = await list(kind, [row], options: favoritesOptions(account: nil), writer: nil)
        #expect(!loggedOut.canToggleSuperFavorite(row))
        await loggedOut.toggleSuperFavorite(row)
        #expect(!loggedOut.isSuperFavorite(row))
        let model = await list(kind, [numberless])
        #expect(!model.canToggleSuperFavorite(numberless))
        let noOptions = await list(kind, [row], options: nil)
        #expect(!noOptions.canToggleSuperFavorite(row))
    }

    /// A refused store write changes nothing; the list says why above its rows.
    @Test(arguments: [Kind.flagged, .favorites])
    func aRefusedSuperFavouriteWriteKeepsTheRowAndSaysWhy(kind: Kind) async {
        let options = FavoritesOptionsModel(
            settings: InMemorySettingsStore(),
            stores: FavoritesStores(
                layout: FavoritesLayoutStore(persistence: InMemorySmallStorePersistence()),
                superFavorites: SuperFavoritesStore(persistence: RefusingSuperFavoritesPersistence()), account: "user1"
            )
        )
        let row = flaggedTopic(1, flag: nil)
        let model = await list(kind, [row], options: options)
        await model.toggleSuperFavorite(row)
        #expect(!model.isSuperFavorite(row))
        #expect(options.storeProblem == "Impossible d’enregistrer les super favoris.")
        #expect(model.actionFailure == nil)
    }
}

/// A super-favourites persistence whose writes are refused.
private struct RefusingSuperFavoritesPersistence: SmallStorePersistence {
    struct Refused: Error {}
    func load() throws -> SuperFavoritesDocument? { nil }
    func save(_ document: SuperFavoritesDocument) throws { throw Refused() }
    func quarantineUnreadableData() throws {}
}
