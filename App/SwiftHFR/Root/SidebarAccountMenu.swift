import Foundation

// Port of HFRswift/Swift/MainWindow.swift (`iPadSidebarNavigationList` `:1876-1904`, `selectedIPadListContent` `:1932-2010`) @ 87fe0d1c.
// Differences: none (#1147).
/// Where the split root's account button is: on the list column, never on the sidebar, as legacy.
enum SidebarAccountMenu {
    /// Whether `destination`'s list column has the account button: Catégories (`:199-205`) and a category's topics (`:803-818`),
    /// Favoris (`Favorites.swift:799-805`), Messages (`MPListView.swift:669-690`). Bookmarks and Alertes Qualitay have « Actualiser »
    /// alone (`BookmarksPlusView.swift:209-222`, `AQPlusView.swift:421-434`), and the other Plus entries have no list column.
    static func isOnListColumn(of destination: SidebarDestination) -> Bool {
        switch destination {
        case .tab(.categories), .tab(.favorites), .tab(.messages): true
        case .tab(.more), .plus: false
        }
    }
}
