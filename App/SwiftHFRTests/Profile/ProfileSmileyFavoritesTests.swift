import Foundation
import HFRParsing
import HFRStorage
@testable import SwiftHFR
import Testing

/// « Favori » / « Retirer » on a member's personal smileys (#1704, legacy `UserProfileView.swift:854-897` @ 87fe0d1c), over the store of
/// the composer's picker.
@MainActor
struct ProfileSmileyFavoritesTests {
    private let store = AppSmileyFavoritesStore(persistence: InMemorySmallStorePersistence())

    private func smiley(_ code: String) -> UserProfileSmiley {
        UserProfileSmiley(id: code, code: code, imageURL: url("https://forum-images.hardware.fr/images/perso/\(code).gif"), title: nil)
    }

    private func favorites(_ haptics: HapticRecorder = HapticRecorder(), account: String = "user1") -> ProfileSmileyFavorites {
        let model = ProfileSmileyFavorites(access: SmileyFavoritesAccess(store: store, account: account))
        model.haptics = haptics.feedback()
        return model
    }

    @Test func theLabelsFollowTheStoreForThisAccountOnly() async throws {
        let mine = smiley("[:user2:1]"), other = smiley("[:user2:2]")
        try await store.add(code: mine.code, url: mine.imageURL, account: "user1")
        try await store.add(code: other.code, url: other.imageURL, account: "user9")
        let model = favorites()
        await model.refresh([mine, other])
        #expect(model.title(for: mine) == "Retirer" && model.symbol(for: mine) == "star.slash")
        #expect(model.title(for: other) == "Favori" && model.symbol(for: other) == "star")
    }

    @Test func favoriAddsTheSmileyToThePickersStore() async {
        let recorder = HapticRecorder()
        let smiley = smiley("[:user2:1]")
        let model = favorites(recorder)
        await model.refresh([smiley])
        await model.toggle(smiley)
        #expect(model.isFavorite(smiley))
        let stored = await store.favorites(for: "user1")
        #expect(stored.map(\.code) == [smiley.code] && stored.map(\.url) == [smiley.imageURL])
        #expect(recorder.played == [.impact(.light)])
        // The composer's picker lists it.
        let picker = SmileyPickerModel(catalogue: [], store: store, account: "user1")
        await picker.loadFavorites()
        #expect(picker.favorites.map(\.code) == [smiley.code])
    }

    @Test func retirerRemovesItAndKeepsTheOthers() async throws {
        let first = smiley("[:user2:1]"), second = smiley("[:user2:2]")
        for item in [first, second] { try await store.add(code: item.code, url: item.imageURL, account: "user1") }
        let model = favorites()
        await model.refresh([first, second])
        await model.toggle(first)
        #expect(!model.isFavorite(first) && model.isFavorite(second))
        #expect(await store.favorites(for: "user1").map(\.code) == [second.code])
    }

    /// The store refuses a write: the button keeps saying what is stored, with no haptic.
    @Test func aRefusedWriteChangesNothing() async {
        let recorder = HapticRecorder()
        let blank = smiley(" ")
        let model = favorites(recorder)
        await model.toggle(blank)
        #expect(!model.isFavorite(blank))
        #expect(recorder.played.isEmpty)
    }

    @Test func aProfileWithoutAnAccountHasNoButton() {
        #expect(UserProfileModel(memberID: 1, source: FakeUserProfiles([])).smileyFavorites == nil)
        let access = SmileyFavoritesAccess(store: store, account: "user1")
        #expect(UserProfileModel(memberID: 1, source: FakeUserProfiles([]), smileyFavorites: access).smileyFavorites != nil)
    }
}
