import CoreGraphics
import SwiftUI
import UIKit

/// Where Noël soft's snowy fir and its gift stand (#1616, #1625; THEMES.md §2 and §4 rules 5, 7 and 9): on the snow piled in the
/// window's bottom trailing corner (`SnowPileLayout.bottomFrames`), at the pile's leading end, sized from a line of body text so
/// that it follows Dynamic Type, up to a height in points. It is drawn behind the bottom bars (`NoelFirScreenLayer`), so the tab
/// bar, the reader's refresh and reply pill and the toolbar are over it.
/// A function of the window's size and its bottom inset only (no band, no keyboard, no scroll), so it is the same place on every
/// screen and never absent: the former layout asked a band between the bars for room and drew nothing in a short one (a phone in
/// landscape, the Duo's cover screen), and its band shrank with the keyboard (#1625). Pure, so the limits are tested.
nonisolated struct NoelFirLayout: Equatable, Sendable {
    /// A line of body text at the default size, in points (`UIFont.preferredFont(forTextStyle: .body).lineHeight` is 20.3).
    static let defaultLineHeight: CGFloat = 20.3
    /// The fir is 3 lines of body text high (operator, 2026-12-02: « 3 à 4 lignes de texte »), but never more than `maxFirHeight`.
    static let firLines: CGFloat = 3
    /// The fir's height never passes this many points, so the largest text size does not lift it over the last lines of a message
    /// (#1625): 3.5 lines of body text at the default size.
    static let maxFirHeight: CGFloat = 72
    /// The gift is shorter than one line (operator, 2026-12-02).
    static let giftLines: CGFloat = 0.8
    /// Width over height of the fir, and of the trimmed gift render (`derive.swift`: 241 × 256).
    static let firAspectRatio: CGFloat = 0.72
    static let giftAspectRatio: CGFloat = 241.0 / 256
    /// How far in from the pile's leading end the fir stands.
    static let pileInset: CGFloat = 8
    /// Where the fir's trailing edge stands from the window's trailing edge when no pile is drawn (no home indicator).
    static let composerClearance: CGFloat = 112
    /// The gift stands this far in from the fir's leading edge, in fractions of the fir's width, left of the trunk.
    static let giftInset: CGFloat = 0.06

    /// The fir and the gift, in the window's coordinates (origin at its top leading corner, the home indicator's inset included).
    let fir: CGRect
    let gift: CGRect

    /// Nil only for a size that is not one (zero, infinite or not a number): any real window has the fir.
    init?(window: CGSize, bottomInset: CGFloat, lineHeight: CGFloat) {
        guard window.width.isFinite, window.height.isFinite, bottomInset.isFinite, lineHeight.isFinite, lineHeight > 0,
              window.width > 0, window.height > 0, bottomInset >= 0 else { return nil }
        let height = min(lineHeight * Self.firLines, Self.maxFirHeight)
        let width = height * Self.firAspectRatio
        let pile = SnowPileLayout.bottomFrames(width: window.width, height: window.height, bottomInset: bottomInset).last
        // On the pile: the trunk's foot sinks half way into the mound. Without a pile, on the window's bottom edge.
        let base = pile.map { $0.minY + $0.height / 2 } ?? window.height
        let leading = pile.map { $0.minX + Self.pileInset } ?? window.width - Self.composerClearance - width
        let x = max(0, min(leading, window.width - width))
        fir = CGRect(x: x, y: base - height, width: width, height: height)
        let giftHeight = min(lineHeight * Self.giftLines, height / 3)
        gift = CGRect(
            x: fir.minX + width * Self.giftInset, y: base - giftHeight,
            width: giftHeight * Self.giftAspectRatio, height: giftHeight
        )
    }

    /// Both pieces together.
    var bounds: CGRect { fir.union(gift) }

    /// One tier of the fir in its unit square (x and y from 0 to 1, y down): a triangle from its apex to its base.
    nonisolated struct Tier: Equatable, Sendable {
        var apexY: CGFloat
        var baseY: CGFloat
        var halfWidth: CGFloat

        /// Half width of the tier at height `y` (between `apexY` and `baseY`).
        func halfWidth(at y: CGFloat) -> CGFloat { halfWidth * (y - apexY) / (baseY - apexY) }

        /// The snow lying on the tier: from the apex down the two sides to `depth` of the tier's height, then a scalloped edge,
        /// as points of the unit square. Flat colour areas with an outline, like the other Noël art (THEMES.md §6).
        var snow: [CGPoint] {
            let depth: CGFloat = 0.5
            let height = baseY - apexY
            let edgeY = apexY + height * depth
            let reach = halfWidth * depth
            let steps: [(CGFloat, CGFloat)] = [(0.2, 0.16), (0.4, 0.04), (0.6, 0.16), (0.8, 0.04)]
            let scallops = steps.map { share, drop in
                CGPoint(x: 0.5 - reach + 2 * reach * share, y: edgeY + height * drop)
            }
            return [CGPoint(x: 0.5, y: apexY), CGPoint(x: 0.5 - reach, y: edgeY)] + scallops
                + [CGPoint(x: 0.5 + reach, y: edgeY)]
        }
    }

    /// The three tiers, top to bottom, each wider and starting above the one below's base.
    static let tiers = [
        Tier(apexY: 0, baseY: 0.42, halfWidth: 0.26),
        Tier(apexY: 0.2, baseY: 0.66, halfWidth: 0.38),
        Tier(apexY: 0.4, baseY: 0.9, halfWidth: 0.5)
    ]
    /// The trunk, in the unit square.
    static let trunk = CGRect(x: 0.43, y: 0.88, width: 0.14, height: 0.12)
}

/// The fir's flat colours and the layer's opacity, as sRGB components, so the contrast is tested (THEMES.md §4 rule 7: ≥ 3:1 on
/// the light and the dark surfaces, whatever the screen behind).
nonisolated enum NoelFirPalette {
    struct RGB: Equatable, Sendable {
        var red: Double
        var green: Double
        var blue: Double
    }

    static let needles = RGB(red: 0.20, green: 0.55, blue: 0.36)
    static let trunk = RGB(red: 0.58, green: 0.40, blue: 0.25)
    static let snow = RGB(red: 0.96, green: 0.98, blue: 1.0)
    /// The outline of the flat style: dark, so the snow and the fir read against a light screen.
    static let outline = RGB(red: 0.07, green: 0.23, blue: 0.17)
    /// A little see-through, since the fir is drawn over the content: text under it still shows (rule 7). The device check decides
    /// whether that is enough (#1616).
    static let opacity = 0.85

    static func color(_ rgb: RGB) -> Color { Color(red: rgb.red, green: rgb.green, blue: rgb.blue) }
}

/// The preference a screen sets while a composer is open on it: the fir is hidden then and only then (operator, 2026-12-02, #1625;
/// THEMES.md §4 rule 5). It follows the composer's own presented state, not a keyboard notification, so the keyboard of another
/// screen moves and hides nothing.
struct NoelFirHiddenKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

/// The snowy fir and its gift of a screen, drawn over the screen's content and under the system's bars, so the bars' glass and
/// buttons are over them (operator, 2026-12-02, #1625). Applied by `appScreenBackground()` to every screen root; it draws only in
/// the screen that holds the fir's place, in a window the screen is not presented over (a sheet is not a screen of the window),
/// and only while the « Sapin et cadeau » switch is on. Static, never touched, never read by VoiceOver (THEMES.md §4 rules 1, 6, 8).
struct NoelFirScreenLayer: View {
    @Environment(SeasonalThemeModel.self) private var seasonal: SeasonalThemeModel?
    @ScaledMetric(relativeTo: .body) private var lineHeight = NoelFirLayout.defaultLineHeight
    @State private var window: NoelWindowMetrics?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                NoelWindowProbe(metrics: $window).frame(maxWidth: .infinity, maxHeight: .infinity)
                if seasonal?.showsFir == true, let window, !window.isPresented,
                   let layout = NoelFirLayout(window: window.size, bottomInset: window.bottomInset, lineHeight: lineHeight) {
                    // Window coordinates to this screen's: the fir belongs to the screen that holds its place (the one column of
                    // a split view that reaches the window's bottom trailing corner).
                    let frame = proxy.frame(in: .global)
                    // The bars are under the screen's own frame: its reach goes down to the window's bottom.
                    let reach = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: window.size.height - frame.minY)
                    if reach.contains(CGPoint(x: layout.fir.midX, y: layout.fir.maxY - 1)) {
                        NoelFirPieces(layout: layout).offset(x: -frame.minX, y: -frame.minY)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// What a screen needs of its window to place the fir.
struct NoelWindowMetrics: Equatable {
    var size: CGSize
    var bottomInset: CGFloat
    /// The screen is inside a presented controller (a sheet, a cover, a popover).
    var isPresented: Bool
}

/// Reads the window's size, its bottom inset and whether the screen is presented, and keeps `metrics` up to date.
private struct NoelWindowProbe: UIViewRepresentable {
    @Binding var metrics: NoelWindowMetrics?

    final class Probe: UIView {
        var onChange: ((NoelWindowMetrics?) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            report()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            report()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            report()
        }

        private func report() {
            let value = window.map {
                NoelWindowMetrics(size: $0.bounds.size, bottomInset: $0.safeAreaInsets.bottom, isPresented: isInsidePresentedController)
            }
            // Never during a SwiftUI update.
            DispatchQueue.main.async { [weak self] in self?.onChange?(value) }
        }

        private var isInsidePresentedController: Bool {
            var responder: UIResponder? = self
            while let next = responder?.next, !(next is UIViewController) { responder = next }
            guard var controller = responder?.next as? UIViewController else { return false }
            while let parent = controller.parent { controller = parent }
            return controller.presentingViewController != nil
        }
    }

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        probe.onChange = { [binding = $metrics] value in if binding.wrappedValue != value { binding.wrappedValue = value } }
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {}
}

/// The fir and the gift at their frames, in the coordinates of the view they are offset in.
private struct NoelFirPieces: View {
    let layout: NoelFirLayout

    var body: some View {
        ZStack(alignment: .topLeading) {
            NoelFirArt()
                .frame(width: layout.fir.width, height: layout.fir.height)
                .offset(x: layout.fir.minX, y: layout.fir.minY)
            Image("NoelGift")
                .resizable()
                .frame(width: layout.gift.width, height: layout.gift.height)
                .offset(x: layout.gift.minX, y: layout.gift.minY)
        }
        .opacity(NoelFirPalette.opacity)
    }
}

/// The tiers, their snow and the trunk, in flat colours with the outline of the other art.
private struct NoelFirArt: View {
    var body: some View {
        GeometryReader { proxy in
            let line = max(1, proxy.size.height * 0.025)
            ZStack {
                UnitShape.rectangle(NoelFirLayout.trunk).fill(NoelFirPalette.color(NoelFirPalette.trunk))
                UnitShape.rectangle(NoelFirLayout.trunk).stroke(outline, lineWidth: line)
                // The lowest tier first: each one above covers the top of the one below.
                ForEach(Array(NoelFirLayout.tiers.enumerated().reversed()), id: \.offset) { _, tier in
                    UnitShape(polygon: tier.polygon).fill(NoelFirPalette.color(NoelFirPalette.needles))
                    UnitShape(polygon: tier.snow).fill(NoelFirPalette.color(NoelFirPalette.snow))
                    UnitShape(polygon: tier.polygon).stroke(outline, style: StrokeStyle(lineWidth: line, lineJoin: .round))
                    UnitShape(polygon: tier.snow).stroke(outline, style: StrokeStyle(lineWidth: line * 0.6, lineJoin: .round))
                }
            }
        }
    }

    private var outline: Color { NoelFirPalette.color(NoelFirPalette.outline) }
}

private extension NoelFirLayout.Tier {
    /// The tier's triangle, in the unit square.
    var polygon: [CGPoint] {
        [CGPoint(x: 0.5, y: apexY), CGPoint(x: 0.5 + halfWidth, y: baseY), CGPoint(x: 0.5 - halfWidth, y: baseY)]
    }
}

/// A closed polygon (or rectangle) given in the unit square, scaled to its frame.
private struct UnitShape: Shape {
    let polygon: [CGPoint]

    /// A rectangle of the unit square.
    static func rectangle(_ rect: CGRect) -> UnitShape {
        UnitShape(polygon: [
            CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY)
        ])
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = polygon.first else { return path }
        func scaled(_ point: CGPoint) -> CGPoint {
            CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
        }
        path.move(to: scaled(first))
        for point in polygon.dropFirst() { path.addLine(to: scaled(point)) }
        path.closeSubpath()
        return path
    }
}
