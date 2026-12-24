import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import Testing

// Legacy's logged-out prompts: Favoris (`Favorites.swift:667-680`) and the topic-list filter note (`MainWindow.swift:699-707`),
// both @ 87fe0d1c (#824).
@MainActor
struct TopicListLoggedOutTests {
    private func model(_ source: TopicSource, loggedIn: Bool, dataSource: FakeDataSource = FakeDataSource()) -> TopicListModel {
        TopicListModel(source: source, dataSource: dataSource, isLoggedIn: { loggedIn })
    }

    @Test(arguments: [TopicSource.favorites, TopicSource.flagged])
    func favorisWithoutAccountIsALoginWallEvenWhenHFRSaysNothing(source: TopicSource) async {
        let list = model(source, loggedIn: false)
        await list.loadIfNeeded()
        #expect(list.loader.value?.emptyReason == .signInRequired(nil))
    }

    @Test(arguments: [TopicSource.favorites, TopicSource.flagged])
    func favorisWithoutAccountShowsLegacyPrompt(source: TopicSource) async {
        let dataSource = FakeDataSource()
        dataSource.favoritesHandler = { _ in FavoritesPage(notice: "Aucun sujet que vous avez lu n'est connu") }
        let list = model(source, loggedIn: false, dataSource: dataSource)
        await list.loadIfNeeded()
        #expect(list.signInPrompt(current: nil) == SignInPrompt(
            title: "Connectez-vous pour accéder aux favoris",
            message: "Ajoutez un pseudo pour charger vos favoris et vos drapeaux.",
            systemImage: "star.slash",
            action: "Ajouter un pseudo",
            target: .newAccount
        ))
    }

    private func row(_ status: AccountSessionStatus) -> AccountRow {
        AccountRow(id: "user1", displayName: "User1", isMain: true, avatar: nil, status: status)
    }

    /// #1952: legacy shows its prompt only with no current account (`isLoggedIn`, `Favorites.swift:476-478` @ 87fe0d1c), whatever
    /// the current account's session: « Ajouter un pseudo » in the account menu logs it in again.
    @Test(arguments: [
        AccountSessionStatus.expired, .restored, .checking, .valid, .checkFailed(.offline)
    ])
    func aCurrentAccountGetsNoPrompt(status: AccountSessionStatus) async {
        let list = model(.favorites, loggedIn: false)
        await list.loadIfNeeded()
        #expect(list.signInPrompt(current: row(status)) == nil)
    }

    @Test func noAccountAtAllAddsOne() async {
        let list = model(.favorites, loggedIn: false)
        await list.loadIfNeeded()
        #expect(list.signInPrompt(current: nil)?.target == .newAccount)
    }

    @Test func favorisWithAnAccountHasNoPrompt() async {
        let list = model(.favorites, loggedIn: true)
        await list.loadIfNeeded()
        #expect(list.signInPrompt(current: nil) == nil)
        #expect(list.loader.value?.emptyReason == .nothing)
    }

    /// Legacy tests the account before any load state (`Favorites.swift:476-478`, `:666-681` @ 87fe0d1c, #1309).
    @Test(arguments: [TopicSource.favorites, TopicSource.flagged])
    func withoutAnAccountThePromptShowsBeforeTheFirstLoad(source: TopicSource) async {
        let accounts = makeModel(store: InMemoryCredentialStore())
        await accounts.restore()
        let list = model(source, loggedIn: false)
        #expect(list.loader.value == nil && !list.loader.isLoading)
        #expect(list.signInPrompt(accounts: accounts)?.target == .newAccount)
        #expect(list.stateRows(accounts: accounts).isEmpty)
    }

    /// While the first load runs too: the page is held, the prompt is already there.
    @Test func withoutAnAccountThePromptShowsWhileTheFirstLoadRuns() async {
        let held = CheckGate()
        let dataSource = FakeDataSource()
        dataSource.favoritesHandler = { _ in
            await held.wait()
            return FavoritesPage()
        }
        let list = model(.favorites, loggedIn: false, dataSource: dataSource)
        let load = held.run { await list.loadIfNeeded() }
        #expect(await held.entered())
        #expect(list.loader.isLoading && list.loader.value == nil)
        #expect(list.signInPrompt(current: nil)?.target == .newAccount)
        await held.open()
        await load.value
        #expect(list.signInPrompt(current: nil)?.target == .newAccount)
    }

    /// At launch no account is current until the store is read: a signed-in member never sees the prompt, before or after.
    @Test func aSignedInMemberNeverSeesThePromptWhileTheAccountsAreRead() async throws {
        let accounts = makeModel(store: try InMemoryCredentialStore(accounts: [Fake.account("user1", main: true)]))
        let list = model(.favorites, loggedIn: true)
        #expect(!accounts.hasRestored && accounts.current == nil)
        #expect(list.signInPrompt(accounts: accounts) == nil)
        #expect(list.stateRows(accounts: accounts).isEmpty)
        await accounts.restore()
        #expect(accounts.current != nil)
        #expect(list.signInPrompt(accounts: accounts) == nil)
        await list.loadIfNeeded()
        #expect(list.signInPrompt(accounts: accounts) == nil)
        #expect(list.stateRows(accounts: accounts) == [.empty("Aucun favori")])
    }

    @Test func aForumListKeepsItsOwnWallWithoutTheFavorisPrompt() async {
        let list = model(.forum(.forum(13), title: "Discussions"), loggedIn: false)
        await list.loadIfNeeded()
        #expect(list.signInPrompt(current: nil) == nil)
    }

    @Test func theFilterNoteWithoutAccountHasLegacyTitleAndSubtitle() async {
        let list = model(.forum(.forum(13), title: "Discussions"), loggedIn: false)
        await list.loadIfNeeded()
        #expect(list.filterNote == FilterNote(
            title: "Connexion requise pour Favoris, Suivis et Lus",
            subtitle: "Vous pouvez consulter \"Tous\" sans compte.",
            systemImage: "person.crop.circle.badge.exclamationmark"
        ))
    }

    @Test func noFilterNoteBeforeTheFirstLoad() {
        #expect(model(.forum(.forum(13), title: "Discussions"), loggedIn: false).filterNote == nil)
    }
}
