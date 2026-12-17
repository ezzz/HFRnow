import SwiftUI

// Port of HFRswift/Swift/CoverScreenThumbActions.swift (`refreshToolbarPlacement`, `coverScreenBottomBackButton`, `:1-35`) and
// HFRswift/Swift/MainToolbar.swift (`MainToolbarContent`, the « Actualiser » item, `:46-58`) @ 87fe0d1c. Differences (GAP-713,
// LOT-147, #1558, #1309): `refreshToolbarPlacement` is ported as is (the lists' « Actualiser », `ToolbarRefreshButton`, at the bottom
// of the toolbar column on the cover screen; LOT-147's device check shows it there on a forum's list and Favoris). No pushed screen
// has a « Retour » of its own on the cover screen: the system back button already heads the column, and a second « ‹ » sat right
// on « Page précédente » on a topic (device check, operator, 2026-11-30, #1558; the lists' one was removed with it).
extension PhoneDisplayKind {
    /// Where a list's « Actualiser » goes: at the bottom of the toolbar column on the iPhone Duo cover screen (thumb reach),
    /// top trailing elsewhere (`CoverScreenThumbActions.swift:6-8` @ 87fe0d1c).
    var refreshToolbarPlacement: ToolbarItemPlacement {
        placesThumbActionsAtBottom ? .bottomBar : .topBarTrailing
    }

    /// Whether the screen's toolbar items are laid out for the cover screen's column, where only the bottom is within thumb reach
    /// (`PhoneDisplayPolicy.placesThumbActionsAtBottom`; read by `AccountMenuButton.placement(on:)`).
    var placesThumbActionsAtBottom: Bool {
        PhoneDisplayPolicy.placesThumbActionsAtBottom(kind: self)
    }
}
