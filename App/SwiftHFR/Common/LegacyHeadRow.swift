import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (ForumTopicsListView.body: the « Sous-forum » picker, the filter and the sign-in note,
// `.listRowInsets` + `.listRowBackground(themePalette.listElevatedBackgroundColor)`, `:679-708`) @ 87fe0d1c; the colour is
// `AppThemePalette.listElevatedBackgroundColor` (`Common.swift:841-843`), scaled by the dark brightness slider with legacy's floor 20
// (`legacyListFill(.elevatedRow)`, #1846: the one owner of this surface). Differences: the pager is the bottom bar here, not a row (#1847).
/// Legacy's head rows (#1847): the rows above a topic list's cards sit on the elevated background and take legacy's insets.
struct LegacyHeadRow: ViewModifier {
    /// Legacy's vertical insets, in points (`MainWindow.swift:679, 696, 707` @ 87fe0d1c).
    static let subforumInset: CGFloat = 8
    static let filterInset: CGFloat = 10
    static let noteInset: CGFloat = 6
    static let sideInset: CGFloat = 16

    let vertical: CGFloat
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets(top: vertical, leading: Self.sideInset, bottom: vertical, trailing: Self.sideInset))
            .listRowBackground(appearance.legacyHeadFill(scheme))
    }
}

extension ThemeAppearance {
    /// legacy's `listElevatedBackgroundColor` (`tertiarySystemGroupedBackground`).
    var legacyHeadBackground: Color {
        Color(uiColor: .tertiarySystemGroupedBackground)
    }
}

extension ThemeAppearance {
    /// The head rows' fill in `scheme`: legacy's elevated surface at the brightness slider in dark (`legacyListFill`, the one owner of
    /// the scaling), the system's `tertiarySystemGroupedBackground` elsewhere.
    func legacyHeadFill(_ scheme: ColorScheme) -> Color {
        legacyListFill(.elevatedRow, scheme: scheme) ?? legacyHeadBackground
    }
}

extension View {
    /// A head row of a topic list (`LegacyHeadRow`).
    func legacyHeadRow(vertical: CGFloat) -> some View { modifier(LegacyHeadRow(vertical: vertical)) }
}
