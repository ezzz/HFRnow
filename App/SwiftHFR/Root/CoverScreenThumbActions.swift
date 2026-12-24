import SwiftUI

// Port of HFRswift/Swift/CoverScreenThumbActions.swift (`coverScreenBottomBackButton`, `:11-35`) @ 87fe0d1c. Differences (GAP-713,
// LOT-147, #1928): the lists' « Actualiser » (`refreshToolbarPlacement`, `:3-9`) is #1309's. A `ToolbarSpacer` places « Retour »:
// flexible on a list, so it goes down to the tab bar as in legacy, whose « Actualiser » is under it (Mac check 2a on #372); fixed on
// a topic, so it is a pill of its own above ‹ ›. Legacy keeps it out of the ‹ › group too (`MessagesView.swift:5639-5646`, `:5696`).
// #1558 had removed it because its « ‹ » sat on « Page précédente »; the parity reset brings it back (#1911).
extension PhoneDisplayKind {
    /// Whether the screen's toolbar items are laid out for the cover screen's column, where only the bottom is within thumb reach
    /// (`PhoneDisplayPolicy.placesThumbActionsAtBottom`; read by `AccountMenuButton.placement(on:)`).
    var placesThumbActionsAtBottom: Bool {
        PhoneDisplayPolicy.placesThumbActionsAtBottom(kind: self)
    }
}

/// The screens that get « Retour » on the cover screen, and what separates it from the other bar items there.
enum CoverScreenBackButtonHost {
    /// A category's topic list (`MainWindow.swift:854` @ 87fe0d1c): at the bottom of the column, above the tab bar.
    case topicList
    /// A topic or a conversation (`MessagesView.swift:5696` @ 87fe0d1c): above the page controls.
    case reader
}

extension View {
    /// On the iPhone Duo cover screen, adds « Retour » at the bottom of the toolbar column of a pushed view, within thumb reach. The
    /// system back button and the edge swipe stay. Nothing on a root screen, nothing on another display.
    func coverScreenBottomBackButton(on host: CoverScreenBackButtonHost) -> some View {
        modifier(CoverScreenBottomBackButton(host: host))
    }
}

private struct CoverScreenBottomBackButton: ViewModifier {
    let host: CoverScreenBackButtonHost
    @Environment(\.phoneDisplayKind) private var phoneDisplayKind
    @Environment(\.isPresented) private var isPresented
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        content.toolbar {
            if PhoneDisplayPolicy.showsBottomBackButton(kind: phoneDisplayKind, isPushed: isPresented) {
                if host == .topicList { ToolbarSpacer(.flexible, placement: .bottomBar) }
                ToolbarItem(placement: .bottomBar) {
                    Button("Retour", systemImage: "chevron.backward") { dismiss() }
                }
                if host == .reader { ToolbarSpacer(.fixed, placement: .bottomBar) }
            }
        }
    }
}
