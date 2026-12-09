import SwiftUI

/// The Samain themes' art on the screen background (`SamainLayout`): static, so it stays with Reduce Motion; drawn once per size,
/// never touched, never read by VoiceOver (THEMES.md §4 rules 6-8). One layer, so where pieces overlap it is never denser than the
/// kind's opacity.
struct SamainBackdrop: View {
    let kind: SamainLayout.Kind
    @Environment(\.seasonalDecorationsHidden) private var hidden
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static func pieces(_ kind: SamainLayout.Kind, _ geometry: BackdropGeometry) -> [SamainLayout.Piece] {
        guard geometry.isKnown else { return [] }
        return SamainLayout.pieces(kind, in: geometry.size, topInset: geometry.top, bottomInset: geometry.bottom)
    }

    var body: some View {
        BackdropReader { geometry in
            ZStack(alignment: .topLeading) {
                ForEach(
                    Array(Self.pieces(kind, geometry).enumerated()),
                    id: \.offset
                ) { piece in
                    SamainPieceView(piece: piece.element, kind: kind)
                        .position(x: piece.element.frame.midX, y: piece.element.frame.midY)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .compositingGroup()
            // The witch sweeps the decorations away: they fade as she passes, at once with Reduce Motion (THEMES.md §5).
            .opacity(hidden ? 0 : kind.opacity)
            .animation(reduceMotion ? nil : .easeIn(duration: NoelPackingModel.duration * 0.6), value: hidden)
            .offset(geometry.offset)
        }
        // The keyboard never moves the art.
        .ignoresSafeArea(.keyboard)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SeasonalDecorationsHiddenKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The seasonal packing is playing: the decorations of the screens' backgrounds are on their way out.
    var seasonalDecorationsHidden: Bool {
        get { self[SeasonalDecorationsHiddenKey.self] }
        set { self[SeasonalDecorationsHiddenKey.self] = newValue }
    }
}
