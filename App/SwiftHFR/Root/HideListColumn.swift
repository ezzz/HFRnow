import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (the detail column's toolbar of `selectedIPadDetail`, `:2032-2043`; `isTopicListHidden`,
// `:2110-2112`; `toggleTopicListVisibility`, `:2275-2279`) @ 87fe0d1c. Differences: the item is on the reader inside the detail
// stack, not on the stack; legacy's toggle only ever hides, as the button is gone once the list is hidden (#1449, GAP-1449).
/// The « Masquer la liste » button of the split root: it leaves the open topic alone, full width. The system's own column control
/// brings the list back.
enum HideListColumn {
    /// Whether the detail column has the button: beside a destination's list (not Réglages, Crédits…), with a topic open, and
    /// while the list is not hidden already.
    static func isOffered(
        visibility: NavigationSplitViewVisibility, hasTopic: Bool, destination: SidebarDestination
    ) -> Bool {
        DuoSplitColumns.usesList(destination) && hasTopic && visibility != .detailOnly
    }
}

/// Hides the list column beside the reader. A type of its own, as `OpenTopicInDetail`: Xcode 27 refuses a bare closure in `@Entry`.
struct HideListColumnAction {
    let hide: @MainActor () -> Void

    @MainActor
    func callAsFunction() { hide() }
}

extension EnvironmentValues {
    /// Hides the list column beside this reader; nil when there is none to hide (`HideListColumn.isOffered`) and in the tab bar root.
    @Entry var hideListColumn: HideListColumnAction?
}

extension View {
    /// Puts « Masquer la liste » at the top left of a split root's reader while its list is shown (`\.hideListColumn`).
    func hideListColumnToolbarItem() -> some View {
        modifier(HideListColumnToolbarItem())
    }
}

private struct HideListColumnToolbarItem: ViewModifier {
    @Environment(\.hideListColumn) private var hideListColumn

    func body(content: Content) -> some View {
        content.toolbar {
            if let hideListColumn {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Masquer la liste", systemImage: "rectangle.leadinghalf.inset.filled", action: hideListColumn.hide)
                }
            }
        }
    }
}
