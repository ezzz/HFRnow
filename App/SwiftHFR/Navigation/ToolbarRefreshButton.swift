import SwiftUI

// Port of the « Actualiser » toolbar button (`MainWindow.swift:206-218`, `:835-846` @ 87fe0d1c): the label « Actualiser » with the
// spinning `ToolbarRefreshIcon`, disabled while the list loads. Placement: top trailing (GAP-713: legacy's bottom bar on the iPhone
// Duo cover screen is not ported, as on Bookmarks and Alertes Qualitay).
/// The « Actualiser » button of a list's toolbar.
struct ToolbarRefreshButton: View {
    let isLoading: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label { Text("Actualiser") } icon: { ToolbarRefreshIcon(isLoading: isLoading) }
        }
        .disabled(isLoading)
    }
}
