import SwiftUI

// Port of HFRswift/Swift/Favorites.swift (toolbar button, :808-846, `showsAllFavoriteSections`, :488-494) @ 87fe0d1c.
// Differences: GAP-1450 (flat sort), the « Tout replier / Tout déplier » context menu stays in « Options » only; the « Non lus / Tous »
// filter (#1058) is a toggle of that menu now (#1834, GAP-1058), not a toolbar button.
/// The Favoris top bar's « show all categories » button: the folded and empty sections (grouped sort) or the categories for the moment
/// (flat sort), filled while on, as legacy's `list.bullet.circle`.
struct FavoritesAllCategoriesButton: View {
    @Bindable var options: FavoritesOptionsModel

    var body: some View {
        let content = Content.make(groupedByCategory: options.groupedByCategory, showsAll: options.showsAllSections)
        Button {
            options.toggleShowsAllSections()
        } label: {
            Label(content.title, systemImage: content.symbol).foregroundStyle(.primary)
        }
        .accessibilityLabel(content.accessibilityLabel)
        .accessibilityAddTraits(options.showsAllSections ? .isSelected : [])
    }

    /// What the button shows for a state: pure, so a test reads it (legacy labels, `Favorites.swift:816-818`, `:838-845`).
    struct Content: Equatable {
        let title: String
        let symbol: String
        let accessibilityLabel: String

        static func make(groupedByCategory: Bool, showsAll: Bool) -> Content {
            Content(
                title: showsAll ? "Masquer les catégories" : "Afficher les catégories",
                symbol: showsAll ? "list.bullet.circle.fill" : "list.bullet.circle",
                accessibilityLabel: groupedByCategory
                    ? (showsAll ? "Masquer les sections repliées" : "Afficher les sections repliées")
                    : (showsAll ? "Masquer les catégories" : "Afficher toutes les catégories")
            )
        }
    }
}

/// « Non lus » is on and no favourite has unread pages (#1058): say so, and offer « Tous ».
struct NoUnreadTopicsView: View {
    let options: FavoritesOptionsModel

    var body: some View {
        ContentUnavailableView {
            Label("Aucun sujet non lu", systemImage: "checkmark.circle")
        } description: {
            Text("Tous tes sujets sont lus.")
        } actions: {
            Button("Afficher tous les sujets") { options.unreadOnly = false }
        }
    }
}
