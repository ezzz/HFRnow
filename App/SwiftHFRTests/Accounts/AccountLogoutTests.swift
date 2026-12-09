import Foundation
import HFRStorage
@testable import SwiftHFR
import Testing

/// #430 (UXD-21): « Déconnexion » of the account menu removes the current account, no server logout, as legacy's
/// `accountsStore.deleteCurrent()` (`Favorites.swift:869-904` @ 87fe0d1c).
@MainActor
struct AccountLogoutTests {
    @Test func logOutRemovesTheCurrentAccountAndTheFirstRemainingBecomesCurrent() async throws {
        let store = try InMemoryCredentialStore(accounts: [Fake.account("user1", main: true), Fake.account("user2")])
        let model = makeModel(store: store)
        await model.restore()

        try model.logOutCurrent()

        #expect(model.rows.map(\.id) == ["user2"])
        #expect(model.current?.id == "user2")
        #expect(model.session(for: "user1") == nil)
    }

    @Test func logOutOfTheOnlyAccountLeavesTheAppLoggedOut() async throws {
        let store = try InMemoryCredentialStore(accounts: [Fake.account("user1", main: true)])
        let model = makeModel(store: store)
        await model.restore()

        try model.logOutCurrent()

        #expect(model.rows.isEmpty)
        #expect(model.current == nil)
        #expect(model.currentSession == nil)
    }

    @Test func logOutWithoutACurrentAccountThrowsAndChangesNothing() async throws {
        let model = makeModel(store: try InMemoryCredentialStore(accounts: []))
        await model.restore()

        #expect(throws: AccountActionError.unknownAccount) { try model.logOutCurrent() }
        #expect(model.rows.isEmpty)
    }

    @Test func theMenuOffersLogOutOnlyWithACurrentAccount() {
        #expect(AccountMenuLogout.isAvailable(hasCurrentAccount: true))
        #expect(!AccountMenuLogout.isAvailable(hasCurrentAccount: false))
    }

    @Test func theConfirmationNamesItsAction() {
        #expect(AlertVerbs.logOut == "Déconnecter")
        #expect(AlertTitles.logOutQuestion == "Déconnexion")
        #expect(AccountMenuLogout.confirmationMessage == "Déconnecter le compte courant ?")
    }
}
