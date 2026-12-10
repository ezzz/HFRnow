import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (ForumTopicsListView.body: the « Sous-forum » picker, the filter and the sign-in note,
// `.listRowInsets` + `.listRowBackground(themePalette.listElevatedBackgroundColor)`, `:679-708`) @ 87fe0d1c; the colour is
// `AppThemePalette.listElevatedBackgroundColor` (`Common.swift:841-843`). Differences: only the colour's light and dark system value,
// not legacy's dark brightness floor (the brightness issue of #1843); the pager is the bottom bar here, not a row (#1847).
/// Legacy's head rows (#1847, THEMES.md §3): the rows above a topic list's cards sit on the elevated background and take legacy's insets.
/// Only the Legacy theme and the classic look: a gallery theme has its tokens, the dense look no cards.
struct LegacyHeadRow: ViewModifier {
    /// Legacy's vertical insets, in points (`MainWindow.swift:679, 697, 708` @ 87fe0d1c).
    static let subforumInset: CGFloat = 8
    static let filterInset: CGFloat = 10
    static let noteInset: CGFloat = 6
    static let sideInset: CGFloat = 16

    let vertical: CGFloat
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.listLook) private var look

    @ViewBuilder func body(content: Content) -> some View {
        if look == .classic, let fill = appearance.legacyHeadBackground {
            content
                .listRowInsets(EdgeInsets(top: vertical, leading: Self.sideInset, bottom: vertical, trailing: Self.sideInset))
                .listRowBackground(fill)
        } else {
            content.densityRowMargin()
        }
    }
}

extension ThemeAppearance {
    /// legacy's `listElevatedBackgroundColor` (`tertiarySystemGroupedBackground`), nil under a gallery theme.
    var legacyHeadBackground: Color? {
        themeVariants == nil ? Color(uiColor: .tertiarySystemGroupedBackground) : nil
    }
}

extension View {
    /// A head row of a topic list under the Legacy theme (`LegacyHeadRow`); `densityRowMargin()` otherwise.
    func legacyHeadRow(vertical: CGFloat) -> some View { modifier(LegacyHeadRow(vertical: vertical)) }
}
