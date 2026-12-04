import CoreGraphics
import SwiftUI
import UIKit

/// Where Noël soft's snowy fir and its gift stand (#1616, #1625, #1652; THEMES.md §2 and §4 rules 5, 7 and 9): one fir for the
/// window, drawn by the app-root overlay, standing on the top edge of the bottom bars of the screen on show (`NoelFirAnchor`):
/// just left of the reader's reply button, above a list's trailing tab. Three body lines tall at the text size in use, never more
/// than four lines of the default size (operator decision O1, 2026-12-04); the gift at its foot, smaller than a line; a little
/// snow under both. It stands over the last visible lines of what scrolls under it, so it is drawn see-through enough for text
/// under it to keep 4.5:1 (`NoelFirPalette.opacity`; the THEMES.md §4 rule 9 exception). Pure, so the limits are tested.
nonisolated struct NoelFirLayout: Equatable, Sendable {
    /// The fir's height in body lines, and its cap in lines of the default size.
    static let lines: CGFloat = 3
    static let maximumLines: CGFloat = 4
    /// The gift's height in body lines (« a bit smaller than one line »), at most this share of the fir's height.
    static let giftLines: CGFloat = 0.8
    static let giftShare: CGFloat = 0.3
    /// The snow under the fir and the gift, in body lines.
    static let snowLines: CGFloat = 0.3
    /// Width over height of the fir, and of the trimmed gift render (`derive.swift`: 241 × 256).
    static let firAspectRatio: CGFloat = 0.72
    static let giftAspectRatio: CGFloat = 241.0 / 256
    /// The gap between the snow and the bars' top edge, so nothing touches the glass.
    static let barGap: CGFloat = 2

    /// The fir, the gift and the snow under them, in the window's coordinates.
    let fir: CGRect
    let gift: CGRect
    let snow: CGRect

    /// The fir's height for a body line of `line` points, when the default text size's line is `defaultLine`.
    static func height(line: CGFloat, defaultLine: CGFloat) -> CGFloat { min(lines * line, maximumLines * defaultLine) }

    /// Nil when the anchor leaves no room for the fir in the window, or a size is not one.
    init?(anchor: NoelFirAnchor, window: CGSize, line: CGFloat, defaultLine: CGFloat) {
        let values = [anchor.barsTop, anchor.trailing, window.width, window.height, line, defaultLine]
        guard values.allSatisfy(\.isFinite), line > 0, defaultLine > 0, window.width > 0, window.height > 0 else { return nil }
        let height = Self.height(line: line, defaultLine: defaultLine)
        let width = height * Self.firAspectRatio
        let foot = min(anchor.barsTop, window.height) - Self.barGap
        let trailing = min(anchor.trailing, window.width)
        let fir = CGRect(x: trailing - width, y: foot - height, width: width, height: height)
        let giftHeight = min(Self.giftLines * line, Self.giftShare * height)
        let giftWidth = giftHeight * Self.giftAspectRatio
        // At the fir's foot, on its leading side, a little out of the lowest tier.
        let gift = CGRect(x: fir.minX - giftWidth * 0.4, y: foot - giftHeight, width: giftWidth, height: giftHeight)
        let snowHeight = Self.snowLines * line
        let snow = CGRect(x: gift.minX - 3, y: foot - snowHeight, width: fir.maxX - gift.minX + 6, height: snowHeight)
        guard fir.minY >= 0, snow.minX >= 0 else { return nil }
        self.fir = fir
        self.gift = gift
        self.snow = snow
    }

    /// The three pieces together.
    var bounds: CGRect { fir.union(gift).union(snow) }

    /// The height of a body line, in points, at the app's type scale and Dynamic Type size (LOT-169).
    @MainActor static func bodyLine(scale: TextScale, size: DynamicTypeSize) -> CGFloat {
        UIFont.systemFont(ofSize: scale.pointSize(.body, at: size)).lineHeight
    }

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
            let depth: CGFloat = 0.4
            let height = baseY - apexY
            let edgeY = apexY + height * depth
            let reach = halfWidth * depth
            let steps: [(CGFloat, CGFloat)] = [(0.2, 0.12), (0.4, 0.03), (0.6, 0.12), (0.8, 0.03)]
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

/// The fir's flat colours and the layer's opacity, as sRGB components, so the contrasts are tested.
nonisolated enum NoelFirPalette {
    struct RGB: Equatable, Sendable {
        var red: Double
        var green: Double
        var blue: Double
    }

    /// A darker green than #1630's, so the shape reads at the layer's opacity (#1652).
    static let needles = RGB(red: 0.08, green: 0.40, blue: 0.22)
    static let trunk = RGB(red: 0.50, green: 0.32, blue: 0.18)
    static let snow = RGB(red: 0.96, green: 0.98, blue: 1.0)
    /// The outline of the flat style: dark, so the snow and the fir read against a light screen.
    static let outline = RGB(red: 0.04, green: 0.18, blue: 0.11)
    /// The colours of the gift render (`NoelGift`): red wrapping, gold ribbon, its dark contour.
    static let giftColours = [
        RGB(red: 0.82, green: 0.12, blue: 0.25), RGB(red: 0.89, green: 0.70, blue: 0.25), RGB(red: 0.15, green: 0.15, blue: 0.18)
    ]
    /// Every colour the layer draws.
    static let all = [needles, trunk, snow, outline] + giftColours
    /// The layer stands over the last lines of the content (#1652, THEMES.md §4 rule 9 exception): the most opaque it can be
    /// while text under it keeps 4.5:1 (black on white, white on black and on the dark grouped card, the snow over white text
    /// being the limit: 4.54:1), tested.
    static let opacity = 0.4

    static func color(_ rgb: RGB) -> Color { Color(red: rgb.red, green: rgb.green, blue: rgb.blue) }
}

/// The one snowy fir and its gift of the window, drawn in the app-root overlay (`SeasonalDecorationsModifier`), over the screens and
/// under nothing else, where the screen on show puts it (`NoelFirAnchors`); without one, on the bottom of the window's safe area,
/// near its trailing edge. The Noël overlay ignores the keyboard, and so do the screens' reports. The caller hides it while a
/// composer is open (THEMES.md §4 rule 5). Static, never touched, never read by VoiceOver (rules 1, 6, 8); one group at
/// `NoelFirPalette.opacity`, so overlapping pieces never add up.
struct NoelFirLayer: View {
    @Environment(NoelFirAnchors.self) private var anchors: NoelFirAnchors?
    @Environment(\.textScale) private var scale
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Read in the body, so a screen's new report redraws the layer.
        let reported = anchors?.current
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            let insets = proxy.safeAreaInsets
            let window = CGSize(
                width: origin.x + proxy.size.width + insets.trailing, height: origin.y + proxy.size.height + insets.bottom
            )
            let anchor = reported ?? NoelFirAnchor(barsTop: window.height - insets.bottom, trailing: window.width - 16)
            if let layout = NoelFirLayout(
                anchor: anchor, window: window, line: NoelFirLayout.bodyLine(scale: scale, size: typeSize),
                defaultLine: NoelFirLayout.bodyLine(scale: .standard, size: .large)
            ) {
                ZStack(alignment: .topLeading) {
                    NoelFirArt()
                        .frame(width: layout.fir.width, height: layout.fir.height)
                        .offset(x: layout.fir.minX - origin.x, y: layout.fir.minY - origin.y)
                    Image("NoelGift")
                        .resizable()
                        .frame(width: layout.gift.width, height: layout.gift.height)
                        .offset(x: layout.gift.minX - origin.x, y: layout.gift.minY - origin.y)
                    Image("NoelSnowPile")
                        .resizable()
                        .frame(width: layout.snow.width, height: layout.snow.height)
                        .offset(x: layout.snow.minX - origin.x, y: layout.snow.minY - origin.y)
                }
                .compositingGroup()
                .opacity(NoelFirPalette.opacity)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The tiers, their snow and the trunk, in flat colours with the outline of the other art.
private struct NoelFirArt: View {
    var body: some View {
        GeometryReader { proxy in
            let line = max(1, proxy.size.height * 0.03)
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
