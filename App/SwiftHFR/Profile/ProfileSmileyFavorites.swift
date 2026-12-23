import HFRParsing
import HFRStorage
import Observation

/// Where the smiley favourites of the current account are: the store the composer's picker reads and writes (LOT-064).
struct SmileyFavoritesAccess: Sendable {
    let store: AppSmileyFavoritesStore
    /// The current account's key.
    let account: String
}

// Port of HFRswift/Swift/UserProfileView.swift (UserProfileSmiliesView, `favoriteCodes`, `refreshFavorites`, `toggleFavorite`,
// :876-897) @ 87fe0d1c. Difference: one list per account, as the picker's (LOT-064); legacy's was the device's.
/// Which personal smileys of the profile on screen are app favourites, and the « Favori » / « Retirer » button of each (#1704).
@MainActor
@Observable
final class ProfileSmileyFavorites {
    /// The codes of the profile's smileys that are favourites, as the store last said.
    private(set) var favoriteCodes: Set<String> = []
    /// The haptic of a change; a test records it.
    @ObservationIgnored var haptics = HapticFeedback.live

    private let access: SmileyFavoritesAccess

    init(access: SmileyFavoritesAccess) {
        self.access = access
    }

    /// Reads which of `smileys` are favourites (legacy, on appear).
    func refresh(_ smileys: [UserProfileSmiley]) async {
        let stored = Set(await access.store.favorites(for: access.account).map(\.code))
        favoriteCodes = stored.intersection(smileys.map(\.code))
    }

    /// Whether `smiley` is a favourite (exact code, as legacy).
    func isFavorite(_ smiley: UserProfileSmiley) -> Bool { favoriteCodes.contains(smiley.code) }

    /// The button's label: « Retirer » on a favourite, « Favori » otherwise.
    func title(for smiley: UserProfileSmiley) -> String { isFavorite(smiley) ? "Retirer" : "Favori" }

    /// The button's symbol.
    func symbol(for smiley: UserProfileSmiley) -> String { isFavorite(smiley) ? "star.slash" : "star" }

    /// Adds `smiley` to the favourites, or removes it. A store that refuses, or already is that way, changes nothing here (legacy's
    /// `guard`); a change is felt as a light impact.
    func toggle(_ smiley: UserProfileSmiley) async {
        let add = !isFavorite(smiley)
        do throws(SmallStoreError) {
            let changed = try await add
                ? access.store.add(code: smiley.code, url: smiley.imageURL, account: access.account)
                : access.store.remove(code: smiley.code, account: access.account)
            guard changed else { return }
        } catch {
            return
        }
        if add { favoriteCodes.insert(smiley.code) } else { favoriteCodes.remove(smiley.code) }
        haptics.impact(.light)
    }
}
