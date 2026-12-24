import SwiftUI

/// What the list screens of the app share (#1543), as two modifiers on the `List`, in the order the screens had them. The rows, the
/// toolbar, the sheets and the loading stay the screen's own. A screen with a strip of its own above the banners (the favourites'
/// store problem) puts it between the two.
///
/// The title and the overlay of the states that are no row (the sign-in prompt). The list look stays each screen's own
/// `.listLook()` on its `List`, so `ListLookSourceTests` finds it next to the list.
struct ListScreenHead<Overlay: View>: ViewModifier {
    let title: String
    let style: ScreenTitleStyle
    var subtitle: String?
    let visibility: TitleVisibility
    @ViewBuilder let overlay: () -> Overlay

    func body(content: Content) -> some View {
        content
            .screenTitle(title, style: style, subtitle: subtitle, visibility: visibility)
            .overlay { overlay() }
    }
}

/// The banner under the bar (a confirmation HFR gave) and the announcement of that confirmation. A failure is no banner: legacy
/// shows it as a red row of the list (`ListStateRow`, #1309). The pager's bottom bar stays the paged lists' own modifier: a list
/// without one must not carry its scroll tracking and bottom-bar toggling.
struct ListScreenFooter: ViewModifier {
    /// HFR's confirmation of a write made from this list, shown above it until closed; nil on a list that has none.
    let confirmation: String?
    let closeConfirmation: () -> Void

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top) {
                // A content-layer card: it pushes the list down, so it stays a material in an inset (LOT-185).
                if let confirmation { ConfirmationBanner(text: confirmation, close: closeConfirmation) }
            }
            .onChange(of: confirmation) { _, text in
                // The banner is not on the focused element: say what HFR confirmed, once, when it arrives.
                if let text { AccessibilityNotification.Announcement(text).post() }
            }
    }
}

extension View {
    /// The head of a list screen (`ListScreenHead`).
    func listScreenHead<Overlay: View>(
        title: String, style: ScreenTitleStyle, subtitle: String? = nil, visibility: TitleVisibility,
        @ViewBuilder overlay: @escaping () -> Overlay
    ) -> some View {
        modifier(ListScreenHead(title: title, style: style, subtitle: subtitle, visibility: visibility, overlay: overlay))
    }

    /// The head of a list screen whose states are all rows of the list (`ListStateRow`): no overlay.
    func listScreenHead(
        title: String, style: ScreenTitleStyle, subtitle: String? = nil, visibility: TitleVisibility
    ) -> some View {
        listScreenHead(title: title, style: style, subtitle: subtitle, visibility: visibility) { EmptyView() }
    }

    /// The footer of a list screen (`ListScreenFooter`).
    func listScreenFooter(confirmation: String? = nil, closeConfirmation: @escaping () -> Void = {}) -> some View {
        modifier(ListScreenFooter(confirmation: confirmation, closeConfirmation: closeConfirmation))
    }
}
