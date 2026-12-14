import SwiftUI
import UIKit

// No legacy counterpart for the colour (an evolution, #1808, the operator's call): legacy @ 87fe0d1c has no side column of the bars.
/// What fills the strip the system lays its bar items in at the side of the window (`\.barsInSideColumn`, #1419), behind the
/// reader. Without it the strip showed the screen's `background`, darker than the page (`surface`) it sits beside.
enum ReaderSideColumn {
    /// The reader page's own background (`ThemeAppearance.readerBackground`: the theme's `surface`, Legacy's page colour), only
    /// when the bars are in a side column; nil elsewhere, which changes nothing in compact width or at the bottom (#1808).
    static func fill(_ appearance: ThemeAppearance, barsInSideColumn: Bool) -> UIColor? {
        barsInSideColumn ? appearance.readerBackground : nil
    }

    /// The reader page's background as a SwiftUI colour, dynamic for light and dark.
    static func backdrop(for theme: ThemeAppearance) -> Color { Color(uiColor: theme.readerBackground) }
}

/// Paints `ReaderSideColumn.fill` behind the reader, through every container safe area: the column runs the window's height, so
/// its corners beside the top inset, the home indicator and the page strip show the page's colour too, not only its middle.
/// The colour is a dynamic one (`ReaderSideColumn.backdrop`), so a flip of light and dark changes a value, not the view's identity.
struct ReaderSideColumnBackground: ViewModifier {
    @Environment(\.themeAppearance) private var appearance
    @Environment(\.barsInSideColumn) private var barsInSideColumn

    func body(content: Content) -> some View {
        content.background {
            if ReaderSideColumn.fill(appearance, barsInSideColumn: barsInSideColumn) != nil {
                ReaderSideColumn.backdrop(for: appearance).ignoresSafeArea(.container)
            }
        }
    }
}
