import SwiftUI

/// The close button of the sheets where legacy writes the word « Fermer » (@ 87fe0d1c, #2056): the poll (`PollView.swift:148-150`), the
/// profile (`UserProfileView.swift:534-538`) and the author's sheet (`MessagesView.swift:6399-6403`). The others have legacy's cross
/// (`SheetCloseToolbarItem`).
struct SheetCloseTextToolbarItem: ToolbarContent {
    var placement = ToolbarItemPlacement.cancellationAction
    /// Disables the button while the sheet must not close (a send in flight).
    var isDisabled = false
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: placement) { Button("Fermer", action: action).disabled(isDisabled) }
    }
}
