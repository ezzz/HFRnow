import SwiftUI
import UIKit

/// The Samain themes' art on the screen background (`SamainLayout`): static, so it stays with Reduce Motion; drawn once per size,
/// never touched, never read by VoiceOver (THEMES.md §4 rules 6–8). One layer, so where pieces overlap it is never denser than the
/// kind's opacity.
struct SamainBackdrop: View {
    let kind: SamainLayout.Kind
    @Environment(\.seasonalDecorationsHidden) private var hidden
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    /// The piece's image: the soft theme's bat as a silhouette in the draft's colour for the scheme, the rest as rendered.
    @ViewBuilder private func art(_ piece: SamainLayout.Piece) -> some View {
        if piece.art == .bat, kind == .soft {
            let colour = scheme == .dark ? SamainLayout.batOnDark : SamainLayout.batOnLight
            Image(piece.art.rawValue)
                .renderingMode(.template)
                .resizable()
                .foregroundStyle(Color(red: Double(colour.red) / 255, green: Double(colour.green) / 255, blue: Double(colour.blue) / 255))
        } else {
            Image(piece.art.rawValue).resizable()
        }
    }

    /// The insets of the window's top and bottom edges that `frame` (in window coordinates) touches, zero elsewhere.
    private static func windowInsets(touching frame: CGRect) -> EdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.lazy.compactMap({ $0.windows.first { $0.isKeyWindow } ?? $0.windows.first }).first else {
            return EdgeInsets()
        }
        let safe = window.safeAreaInsets
        return EdgeInsets(
            top: frame.minY < 0.5 ? safe.top : 0, leading: 0,
            bottom: frame.maxY > window.bounds.height - 0.5 ? safe.bottom : 0, trailing: 0
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let reported = proxy.safeAreaInsets
            // A navigation container's background runs under the bars and reports no insets (measured: all zero on an iPhone 18 Pro,
            // #1469); the bars are still there, so the edges it touches take the window's insets. A background that does report
            // insets starts at the safe area: its size and origin are corrected as before.
            let bleeds = reported.top == 0 && reported.bottom == 0 && reported.leading == 0 && reported.trailing == 0
            let edges = bleeds ? Self.windowInsets(touching: proxy.frame(in: .global)) : reported
            let size = bleeds ? proxy.size : CGSize(
                width: proxy.size.width + reported.leading + reported.trailing,
                height: proxy.size.height + reported.top + reported.bottom
            )
            ZStack(alignment: .topLeading) {
                ForEach(
                    Array(SamainLayout.pieces(kind, in: size, topInset: edges.top, bottomInset: edges.bottom).enumerated()),
                    id: \.offset
                ) { piece in
                    art(piece.element)
                        .frame(width: piece.element.frame.width, height: piece.element.frame.height)
                        .scaleEffect(x: piece.element.mirrored ? -1 : 1, y: 1)
                        // The web behind the navigation button is faded before the rim, so its halo fades with it (THEMES.md §4 rule 9).
                        .opacity(piece.element.opacity)
                        .position(x: piece.element.frame.midX, y: piece.element.frame.midY)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .compositingGroup()
            .samainRim(scheme, enabled: kind == .soft)
            // The witch sweeps the decorations away: they fade as she passes, at once with Reduce Motion (THEMES.md §5).
            .opacity(hidden ? 0 : kind.opacity)
            .animation(reduceMotion ? nil : .easeIn(duration: NoelPackingModel.duration * 0.6), value: hidden)
            .offset(x: bleeds ? 0 : -reported.leading, y: bleeds ? 0 : -reported.top)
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
