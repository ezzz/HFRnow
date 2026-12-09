import SwiftUI
import UIKit

// No legacy counterpart for the colour (an evolution, #1808, the operator's call): legacy @ 87fe0d1c has no side column of the bars.
/// What fills the strip the system lays its bar items in at the side of the window (`\.barsInSideColumn`, #1419), behind the
/// reader. Without it the strip showed the screen's `background`, darker than the page (`surface`) it sits beside.
enum ReaderSideColumn {
    /// The reader page's own background (`ThemeAppearance.readerBackground`: the theme's `surface`, Legacy's page colour,
    /// nothing over a drawn backdrop), only when the bars are in a side column; nil elsewhere, which changes nothing in compact
    /// width or at the bottom (#1808).
    static func fill(_ appearance: ThemeAppearance, barsInSideColumn: Bool) -> UIColor? {
        barsInSideColumn ? appearance.readerBackground : nil
    }
}

/// Paints `ReaderSideColumn.fill` behind the reader, through the horizontal safe area the side column occupies. The colour is a
/// dynamic one, so a flip of light and dark changes a value, not the view's identity.
struct ReaderSideColumnBackground: ViewModifier {
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.barsInSideColumn) private var barsInSideColumn

    func body(content: Content) -> some View {
        content.background {
            if let fill = ReaderSideColumn.fill(appearance, barsInSideColumn: barsInSideColumn) {
                Color(uiColor: fill).ignoresSafeArea(edges: .horizontal)
            }
        }
    }
}
