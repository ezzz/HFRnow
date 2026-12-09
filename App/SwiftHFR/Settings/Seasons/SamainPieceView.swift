import SwiftUI

/// One Samain image as the theme draws it: the soft theme's bat as a silhouette in the draft's colour for the scheme
/// (`SamainLayout.batOnLight`, `batOnDark`), every other image as rendered.
struct SamainArtImage: View {
    let art: SamainLayout.Art
    let soft: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if art == .bat, soft {
            let colour = scheme == .dark ? SamainLayout.batOnDark : SamainLayout.batOnLight
            Image(art.rawValue)
                .renderingMode(.template)
                .resizable()
                .foregroundStyle(Color(red: Double(colour.red) / 255, green: Double(colour.green) / 255, blue: Double(colour.blue) / 255))
        } else {
            Image(art.rawValue).resizable()
        }
    }
}

/// A piece of the backdrop's layout, drawn: the art, its dark rim and its own opacity, in that order. A faded piece gets no rim:
/// the rim's four stacked hard shadows rebuild a faded piece to near-opaque white (measured 234 / 255 on the web at 25 %, review of
/// #1489), which is what the fade is there to prevent.
struct SamainPieceView: View {
    let piece: SamainLayout.Piece
    let kind: SamainLayout.Kind
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        SamainArtImage(art: piece.art, soft: kind == .soft)
            .frame(width: piece.frame.width, height: piece.frame.height)
            .scaleEffect(x: piece.mirrored ? -1 : 1, y: 1)
            .samainRim(scheme, enabled: kind == .soft && piece.opacity == 1)
            .opacity(piece.opacity)
    }
}

/// The candelabra and the small bat of Spooktober soft, beside a large title (board `theme-samain.jpg`). They are part of the
/// title's row, so they scroll with it and never sit under a row, and `samainTitleArt()` draws them only where they fit on the
/// title's line: a title that would wrap, or a large Dynamic Type size, leaves them out (#1469, rule 7).
struct SamainTitleArt: View {
    static let candelabraHeight: CGFloat = 40
    static let batHeight: CGFloat = 14
    static let spacing: CGFloat = 6
    @Environment(\.colorScheme) private var scheme
    @Environment(\.seasonalDecorationsHidden) private var hidden

    var body: some View {
        HStack(alignment: .top, spacing: Self.spacing) {
            SamainArtImage(art: .candelabra, soft: true)
                .frame(width: Self.candelabraHeight * SamainLayout.Art.candelabra.aspectRatio, height: Self.candelabraHeight)
            SamainArtImage(art: .bat, soft: true)
                .frame(width: Self.batHeight * SamainLayout.Art.bat.aspectRatio, height: Self.batHeight)
                .padding(.top, 8)
        }
        .samainRim(scheme)
        .opacity(hidden ? 0 : 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SamainTitleArtModifier: ViewModifier {
    @Environment(\.themeAppearance) private var appearance

    func body(content: Content) -> some View {
        if appearance.themeDecorations == SamainLayout.Kind.soft.rawValue {
            // The first candidate is taken only if its ideal width fits: the title on one line, then the art.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    content.lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    SamainTitleArt()
                }
                content
            }
        } else {
            content
        }
    }
}

extension View {
    /// Spooktober soft's candelabra and bat after a large title, where they fit on its line.
    func samainTitleArt() -> some View { modifier(SamainTitleArtModifier()) }
}
