import SwiftUI

// Port of the « Actualiser » toolbar button (`MainWindow.swift:206-218`, `:835-846`, `MainToolbar.swift:46-58` @ 87fe0d1c): the label
// « Actualiser » with the spinning `ToolbarRefreshIcon`, disabled while the list loads. Placement:
// `PhoneDisplayKind.refreshToolbarPlacement` (`CoverScreenThumbActions.swift`), at the bottom of the toolbar column on the iPhone Duo cover
// screen, as legacy.
/// The « Actualiser » button of a list's toolbar.
struct ToolbarRefreshButton: View {
    let isLoading: Bool
    /// Favoris and Messages draw the icon in `.primary` (legacy's `MainToolbarContent`, `MainToolbar.swift:51-56`); Catégories and
    /// the forums' topic lists keep the window tint (`MainWindow.swift:210-216`, `:381-392`).
    var usesPrimaryStyle = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if usesPrimaryStyle {
                Label { Text("Actualiser") } icon: { ToolbarRefreshIcon(isLoading: isLoading) }.foregroundStyle(.primary)
            } else {
                Label { Text("Actualiser") } icon: { ToolbarRefreshIcon(isLoading: isLoading) }
            }
        }
        .disabled(isLoading)
    }
}
