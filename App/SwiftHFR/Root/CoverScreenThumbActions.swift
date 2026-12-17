import SwiftUI

// Port of HFRswift/Swift/CoverScreenThumbActions.swift (`refreshToolbarPlacement`, `coverScreenBottomBackButton`, `:1-35`) and
// HFRswift/Swift/MainToolbar.swift (`MainToolbarContent`, the « Actualiser » item, `:46-58`) @ 87fe0d1c. Differences (GAP-713,
// LOT-147, #1558, #1309): of it only the question « is this the cover screen? » is ported. The lists' « Actualiser »
// (`ToolbarRefreshButton`) stays at the top trailing on the cover screen too, where legacy puts it at the bottom (drawn at the
// top, a defect). No pushed screen has a « Retour » of its own on the cover screen either: the system back button already heads
// the column, and a second « ‹ » sat right on « Page précédente » on a topic (device check, operator, 2026-11-30, #1558; the
// lists' one was removed with it).
extension PhoneDisplayKind {
    /// Whether the screen's toolbar items are laid out for the cover screen's column, where only the bottom is within thumb reach
    /// (`PhoneDisplayPolicy.placesThumbActionsAtBottom`; read by `AccountMenuButton.placement(on:)`).
    var placesThumbActionsAtBottom: Bool {
        PhoneDisplayPolicy.placesThumbActionsAtBottom(kind: self)
    }
}
