import SwiftUI

/// What the list screens of the app share (#1543), as two modifiers on the `List`, in the order the screens had them. The rows, the
/// toolbar, the sheets and the loading stay the screen's own. A screen with a strip of its own above the banners (the favourites'
/// store problem) puts it between the two.
///
/// The title and the state overlay. The list look stays each screen's own `.listLook()` on its `List`,
/// so `ListLookSourceTests` finds it next to the list.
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

/// The banners under the bar (a confirmation HFR gave, the failure of a reload that kept its rows) and the announcement of that
/// confirmation. The pager's bottom bar stays the paged lists' own modifier: a list without one must not carry its scroll
/// tracking and bottom-bar toggling.
struct ListScreenFooter<Value: Sendable>: ViewModifier {
    let loader: ContentLoader<Value>
    /// HFR's confirmation of a write made from this list, shown above it until closed; nil on a list that has none.
    let confirmation: String?
    let closeConfirmation: () -> Void
    let retry: () async -> Void

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top) {
                // Content-layer cards: they push the list down, so they stay materials in an inset (LOT-185). Both can show: a
                // message HFR confirmed stays confirmed when the reload after it fails.
                VStack(spacing: 8) {
                    if let confirmation { ConfirmationBanner(text: confirmation, close: closeConfirmation) }
                    if let error = loader.error, loader.value != nil { LoadFailureBanner(error: error, retry: retry) }
                }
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

    /// The footer of a list screen (`ListScreenFooter`).
    func listScreenFooter<Value: Sendable>(
        loader: ContentLoader<Value>, confirmation: String? = nil, closeConfirmation: @escaping () -> Void = {},
        retry: @escaping () async -> Void
    ) -> some View {
        modifier(ListScreenFooter(loader: loader, confirmation: confirmation, closeConfirmation: closeConfirmation, retry: retry))
    }
}
