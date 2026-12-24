import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// #1309: what each list says through its model's `stateRows` and whether it draws its rows (`showsRows`), against legacy @ 87fe0d1c.
/// A reply that fails from its second call on, so a list first loads then fails.
private final class FailsAfterFirst: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0

    /// True from the second call on.
    func next() -> Bool { lock.withLock { calls += 1; return calls > 1 } }
}

private let offlineRow = ListStateRow.error("Erreur : Vérifiez votre connexion puis réessayez.")

@MainActor private let expiredAccount = AccountRow(id: "user1", displayName: "User1", isMain: true, avatar: nil, status: .expired)

@MainActor
struct ForumListStateRowsTests {
    @Test func nothingIsSaidBeforeTheFirstLoad() {
        let model = ForumListModel(dataSource: FakeDataSource())
        #expect(model.stateRows.isEmpty && !model.showsRows)
    }

    @Test func anEmptyHomePageSaysAucuneCategorie() async {
        let model = ForumListModel(dataSource: FakeDataSource())
        await model.loadIfNeeded()
        #expect(model.stateRows == [.empty("Aucune categorie")])
    }

    @Test func aFailedReloadClearsTheRowsAndShowsOnlyTheError() async {
        let source = FakeDataSource()
        let flip = FailsAfterFirst()
        source.forumHandler = { () async throws(ListLoadError) -> ForumListPage in
            if flip.next() { throw .offline }
            return ForumListPage(forums: [ForumCategory(categoryID: .forum(1), title: "Hardware", path: "/hfr/Hardware/liste_sujet-1.htm")])
        }
        let model = ForumListModel(dataSource: source)
        await model.loadIfNeeded()
        #expect(model.showsRows && model.stateRows.isEmpty)
        await model.reload()
        // `MainWindow.swift:33-34`: legacy sets `forums = []` when a load fails.
        #expect(!model.showsRows)
        #expect(model.stateRows == [offlineRow])
    }
}

@MainActor
struct TopicListStateRowsTests {
    private func model(_ source: TopicSource, loggedIn: Bool = true, dataSource: FakeDataSource) -> TopicListModel {
        TopicListModel(source: source, dataSource: dataSource, isLoggedIn: { loggedIn })
    }

    @Test func anEmptyCategorySaysAucunTopic() async {
        let dataSource = FakeDataSource()
        dataSource.topicHandler = { _, _ in TopicListPage() }
        let list = model(.forum(.forum(1), title: "Hardware"), dataSource: dataSource)
        await list.loadIfNeeded()
        #expect(list.stateRows(current: nil) == [.empty("Aucun topic")])
    }

    @Test func aCategoryIgnoresHFRsNotice() async {
        // `ObjCForumTopicsLoaderWorker.m:163-174` @ 87fe0d1c: a category list drops `statusInfo`.
        let dataSource = FakeDataSource()
        dataSource.topicHandler = { _, _ in TopicListPage(notice: "Aucun sujet") }
        let list = model(.forum(.forum(1), title: "Hardware"), dataSource: dataSource)
        await list.loadIfNeeded()
        #expect(list.stateRows(current: nil) == [.empty("Aucun topic")])
    }

    @Test(arguments: [TopicSource.favorites, TopicSource.flagged])
    func anEmptyFavorisSaysAucunFavori(source: TopicSource) async {
        let list = model(source, dataSource: FakeDataSource())
        await list.loadIfNeeded()
        #expect(list.stateRows(current: nil) == [.empty("Aucun favori")])
    }

    @Test(arguments: [TopicSource.favorites, TopicSource.flagged])
    func hfrsNoticeOnFavorisIsALegacyErrorRow(source: TopicSource) async {
        // `ObjCFavoritesLoaderWorker.m:65`, `:83-89`: the `.hop` text is thrown, shown as « Erreur : … ».
        let dataSource = FakeDataSource()
        dataSource.favoritesHandler = { _ in FavoritesPage(notice: "Veuillez vous identifier") }
        let list = model(source, dataSource: dataSource)
        await list.loadIfNeeded()
        #expect(list.stateRows(current: nil) == [.error("Erreur : Veuillez vous identifier")])
    }

    @Test func loggedOutFavorisShowsThePromptNotARow() async {
        let list = model(.favorites, loggedIn: false, dataSource: FakeDataSource())
        await list.loadIfNeeded()
        #expect(list.signInPrompt(current: nil) != nil)
        #expect(list.stateRows(current: nil).isEmpty)
    }

    /// A current account whose session lapsed has no prompt (#1952), so the list says what legacy says: HFR's notice as the error,
    /// legacy's « Authentification requise » when the notice has no text, « Aucun favori » on a list page without a topic
    /// (`ObjCFavoritesLoaderWorker.m:80-89` throws only on a page whose body has no id). Never a blank list.
    @Test(arguments: [
        (nil, .empty("Aucun favori")),
        ("", .error("Erreur : Authentification requise")),
        ("Veuillez vous identifier", .error("Erreur : Veuillez vous identifier"))
    ] as [(String?, ListStateRow)])
    func aCurrentAccountWithoutASessionGetsARowNotABlankFavoris(notice: String?, expected: ListStateRow) async {
        let dataSource = FakeDataSource()
        dataSource.favoritesHandler = { _ in FavoritesPage(notice: notice) }
        let list = model(.favorites, loggedIn: false, dataSource: dataSource)
        await list.loadIfNeeded()
        #expect(list.signInPrompt(current: expiredAccount) == nil)
        #expect(list.stateRows(current: expiredAccount) == [expected])
        #expect(list.stateRows(current: nil).isEmpty, "without an account the prompt alone shows")
    }

    /// Without an account a failed load shows the prompt alone, a first load included; with one, the error row alone
    /// (`Favorites.swift:666-686` @ 87fe0d1c: the account is tested before the error).
    @Test(arguments: [TopicSource.favorites, TopicSource.flagged])
    func aFailedFavorisLoadShowsThePromptWithoutAnAccountAndTheErrorWithOne(source: TopicSource) async {
        let dataSource = FakeDataSource()
        dataSource.favoritesHandler = { _ async throws(ListLoadError) -> FavoritesPage in throw .offline }
        let list = model(source, loggedIn: false, dataSource: dataSource)
        await list.loadIfNeeded()
        #expect(list.loader.value == nil && list.loader.error == .offline)
        #expect(list.signInPrompt(current: nil)?.target == .newAccount)
        #expect(list.stateRows(current: nil).isEmpty)
        #expect(list.signInPrompt(current: expiredAccount) == nil)
        #expect(list.stateRows(current: expiredAccount) == [offlineRow])
    }

    @Test func aFailedReloadOfLoggedOutFavorisKeepsThePrompt() async {
        let dataSource = FakeDataSource()
        let flip = FailsAfterFirst()
        dataSource.favoritesHandler = { _ async throws(ListLoadError) -> FavoritesPage in
            if flip.next() { throw .offline }
            return FavoritesPage()
        }
        let list = model(.favorites, loggedIn: false, dataSource: dataSource)
        await list.loadIfNeeded()
        await list.refresh()
        #expect(list.loader.error == .offline)
        #expect(list.signInPrompt(current: nil)?.target == .newAccount)
        #expect(list.stateRows(current: nil).isEmpty)
    }

    @Test func aFailedForumListWithoutAnAccountShowsTheError() async {
        let dataSource = FakeDataSource()
        dataSource.topicHandler = { _, _ async throws(ListLoadError) -> TopicListPage in throw .offline }
        let list = model(.forum(.forum(1), title: "Hardware"), loggedIn: false, dataSource: dataSource)
        await list.loadIfNeeded()
        #expect(list.signInPrompt(current: nil) == nil)
        #expect(list.stateRows(current: nil) == [offlineRow])
    }

    @Test func aFailedReloadClearsTheRowsAndShowsOnlyTheError() async {
        let dataSource = FakeDataSource()
        let flip = FailsAfterFirst()
        dataSource.topicHandler = { _, page async throws(ListLoadError) -> TopicListPage in
            if flip.next() { throw .offline }
            return topicPage(page: page)
        }
        let list = model(.forum(.forum(1), title: "Hardware"), dataSource: dataSource)
        await list.loadIfNeeded()
        #expect(list.showsRows && list.stateRows(current: nil).isEmpty)
        await list.refresh()
        #expect(!list.showsRows)
        #expect(list.stateRows(current: nil) == [offlineRow])
    }
}

@MainActor
struct MessageListStateRowsTests {
    private func model(_ source: FakePrivateMessages, loggedIn: Bool = true) -> MessageListModel {
        MessageListModel(source: source, isLoggedIn: { loggedIn })
    }

    @Test func anEmptyMailboxSaysAucunMessage() async {
        let source = FakePrivateMessages()
        source.handler = { _ in PrivateMessageListPage() }
        let list = model(source)
        await list.onAppear()
        #expect(list.stateRows(current: nil) == [.empty("Aucun message")])
    }

    @Test func loggedOutShowsThePromptNotARow() async {
        let source = FakePrivateMessages()
        source.handler = { _ in PrivateMessageListPage() }
        let list = model(source, loggedIn: false)
        await list.onAppear()
        #expect(list.stateRows(current: nil).isEmpty)
    }

    /// #1952: no prompt while an account is current, so legacy's row shows, never a blank list (`MPListView.swift:599-602`).
    @Test func aCurrentAccountWithoutASessionSaysAucunMessage() async {
        let list = model(FakePrivateMessages(), loggedIn: false)
        await list.onAppear()
        #expect(list.signInPrompt(current: expiredAccount) == nil)
        #expect(list.stateRows(current: expiredAccount) == [.empty("Aucun message")])
    }

    @Test func aFailedReloadClearsTheRowsAndShowsOnlyTheError() async {
        let source = FakePrivateMessages()
        let flip = FailsAfterFirst()
        source.handler = { page async throws(ListLoadError) -> PrivateMessageListPage in
            if flip.next() { throw .offline }
            return messagePage(page: page)
        }
        let list = model(source)
        await list.onAppear()
        #expect(list.showsRows && list.stateRows(current: nil).isEmpty)
        await list.refresh()
        #expect(!list.showsRows)
        #expect(list.stateRows(current: nil) == [offlineRow])
    }
}

@MainActor
struct BookmarksStateRowsTests {
    @Test func noBookmarkSaysAucunBookmark() async throws {
        let text = try bookmarkDocumentText([])
        let fixture = try await MPStorageSyncModelTests.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7, base: text), text: text)
        let model = BookmarksModel(mpStorage: fixture.model)
        await model.load()
        #expect(model.stateRows == [.empty("Aucun bookmark")])
    }
}
