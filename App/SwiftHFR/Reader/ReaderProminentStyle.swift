import SwiftUI

extension View {
    /// The bar's one primary action (#1830): Liquid Glass filled with the accent (`.glassProminent`) for Legacy; under a gallery
    /// theme the capsule filled with its `accent` and labelled in its `onAccent` (`ThemedProminentButtonStyle`, held at 4.5:1 by
    /// the theme's contrast rules), as `appProminentButtonStyle`. Not prominent: the view unchanged, in the container's style.
    func readerProminent(_ isProminent: Bool) -> some View { modifier(ReaderProminentStyle(isProminent: isProminent)) }
}

private struct ReaderProminentStyle: ViewModifier {
    let isProminent: Bool
    @Environment(\.themeAppearance) private var appearance

    @ViewBuilder func body(content: Content) -> some View {
        if !isProminent {
            content
        } else if let fill = appearance.themeColor(\.accent), let label = appearance.themeColor(\.onAccent) {
            content.buttonStyle(ThemedProminentButtonStyle(fill: Color(uiColor: fill), label: Color(uiColor: label)))
        } else {
            content.buttonStyle(.glassProminent)
        }
    }
}
