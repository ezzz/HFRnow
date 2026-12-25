import SwiftUI

/// What the list screens of the app share (#1543), as a modifier on the `List`. The rows, the toolbar, the sheets and the loading stay
/// the screen's own. A failure is no banner: legacy shows it as a red row of the list (`ListStateRow`, #1309).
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
}
