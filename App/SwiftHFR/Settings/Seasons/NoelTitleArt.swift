import CoreGraphics
import HFRStorage
import SwiftUI

// New in SwiftHFR (#1617, operator 2026-12-02): legacy's Christmas mode had no title art (GAP-147).
/// Noël abusé's large titles (#1617, THEMES.md §4 rules 7 and 9): red, with snow lying on the letters and a coloured garland hung
/// over them. Everything is in the title's own row (the garland in a band added above the text), so it scrolls with the title and
/// never covers the status bar, a bar button or a badge, like `SamainTitleArt`. The text itself is never changed in size or
/// clipped: a long or wrapped title, or a large Dynamic Type size, only gets a garland as wide as its text. Pure, so the colour and
/// the garland's pieces are tested.
nonisolated enum NoelTitleArt {
    /// The red of the titles: lighter than the theme's accent (#B3122E, 2.1:1 on the green), so a large title keeps ≥ 3:1 on
    /// Noël abusé's `background` even over a white pixel of the backdrop's art at `NoelAbuseLayout.artOpacity` (rule 7).
    static let red = ThemeColor(hex: 0xFF4D5E)
    /// The garland's height, and the band it hangs in above the text.
    static let garlandHeight: CGFloat = 16
    /// How deep the snow lies on the top edge of each letter, in fractions of the font's point size.
    static let snowDepth: CGFloat = 0.12

    /// The garland pieces side by side from the leading edge, as many as cover `width` (the last one cut at the text's end); none
    /// for an empty width.
    static func garland(width: CGFloat) -> [CGRect] {
        guard width.isFinite, width > 0 else { return [] }
        let piece = garlandHeight * NoelAbuseLayout.garlandAspectRatio
        let count = Int((width / piece).rounded(.up))
        return (0..<count).map { CGRect(x: CGFloat($0) * piece, y: 0, width: piece, height: garlandHeight) }
    }

    static var color: Color { Color(uiColor: red.uiColor) }
}

private struct NoelTitleArtModifier: ViewModifier {
    @Environment(\.themeAppearance) private var appearance
    /// The elves of the packing take the decorations down: the garland and the snow fade with the rest.
    @Environment(\.seasonalDecorationsHidden) private var hidden
    /// The snow's depth, from the large title's size at the current Dynamic Type size (34 pt at the default size).
    @ScaledMetric(relativeTo: .largeTitle) private var snow: CGFloat = 34 * NoelTitleArt.snowDepth

    func body(content: Content) -> some View {
        if appearance.themeDecorations == SeasonalTheme.noelAbuseDecorations {
            content
                // Inside `themedTitle()`, so the red wins over the theme's title colour.
                .foregroundStyle(NoelTitleArt.color)
                .overlay { snowOnLetters(content) }
                .padding(.top, NoelTitleArt.garlandHeight)
                .overlay(alignment: .top) { garland }
        } else {
            content
        }
    }

    /// The top edge of every glyph in white: the text's shape less the same shape moved down by the snow's depth.
    private func snowOnLetters(_ content: Content) -> some View {
        Color.white
            .mask {
                ZStack {
                    content
                    content.offset(y: snow).blendMode(.destinationOut)
                }
                .compositingGroup()
            }
            .opacity(hidden ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The pieces across the text's width, cut at its end.
    private var garland: some View {
        GeometryReader { proxy in
            ForEach(NoelTitleArt.garland(width: proxy.size.width).enumerated(), id: \.offset) { piece in
                Image("NoelGarland")
                    .resizable()
                    .frame(width: piece.element.width, height: piece.element.height)
                    .position(x: piece.element.midX, y: piece.element.midY)
            }
        }
        .frame(height: NoelTitleArt.garlandHeight)
        .clipped()
        .opacity(hidden ? 0 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Noël abusé's red, snowy large title under its garland (#1617); any other theme leaves the title as it is. Applied before
    /// `themedTitle()`, whose colour it overrides.
    func noelTitleArt() -> some View { modifier(NoelTitleArtModifier()) }
}
