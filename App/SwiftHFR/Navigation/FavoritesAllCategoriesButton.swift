import HFRModels
import SwiftUI

// Port of HFRswift/Swift/Favorites.swift (toolbar button and its context menu, :808-846, `showsAllFavoriteSections`, :488-494) @
// 87fe0d1c. Differences: GAP-1450 (flat sort).
/// The Favoris top bar's « show all categories » button: the folded and empty sections (grouped sort) or the categories for the moment
/// (flat sort), filled while on, as legacy's `list.bullet.circle`. A long press offers « Tout replier » and « Tout déplier », as legacy.
struct FavoritesAllCategoriesButton: View {
    @Bindable var options: FavoritesOptionsModel
    /// The favourites page the list shows, for « Tout replier »; nil before it loads.
    let page: FavoritesPage?

    var body: some View {
        let content = Content.make(groupedByCategory: options.groupedByCategory, showsAll: options.showsAllSections)
        Button {
            options.toggleShowsAllSections()
        } label: {
            Label(content.title, systemImage: content.symbol).foregroundStyle(.primary)
        }
        // Legacy's long-press menu (`Favorites.swift:822-837` @ 87fe0d1c), with its empty preview.
        .contextMenu {
            Group {
                Button("Tout replier", systemImage: "rectangle.compress.vertical") {
                    if let page { Task { await options.collapseAll(in: page) } }
                }
                .disabled(page.map { !options.canCollapseMore(in: $0) } ?? true)
                Button("Tout déplier", systemImage: "rectangle.expand.vertical") { Task { await options.expandAll() } }
                    .disabled(!options.layout.groupedByCategory || options.collapsedSections.isEmpty)
            }
            .menuItemsInLabelColor()
        } preview: {
            Color.clear.frame(width: 1, height: 1)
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
