import SwiftUI

// Port of HFRswift/Swift/Favorites.swift (`sectionHeader`, the fold indicator of a category header) @ 87fe0d1c. Differences: none;
// one definition for the topic list's header and the folded-categories rows (#1791), so neither draws a chevron of its own (#825).
/// The fold indicator of a category: pointing right when the category is folded, down when it is open.
struct SectionFoldChevron: View {
    let isCollapsed: Bool

    var body: some View {
        Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
            .font(.caption.weight(.semibold))
    }
}
