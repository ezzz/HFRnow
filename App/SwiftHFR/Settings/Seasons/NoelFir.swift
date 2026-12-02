import CoreGraphics
import SwiftUI
import UIKit

/// Where Noël soft's snowy fir and its gift stand (#1616, #1625; THEMES.md §2 and §4 rules 5, 7 and 9): one fir for the whole
/// window, in the strip of the snow pile that shows below the bottom bars (the floating tab bar, the reader's refresh and reply
/// pill, the toolbar), between the bars' bottom edge and the window's bottom edge: in the snow strip below the trailing tab or pill,
/// clear of them (operator arbitration, 2026-12-02), on the pile's trailing drift (`SnowPileLayout.bottomFrames`), so it touches
/// no bar and no button. The strip is the home indicator's inset less the bars'
/// own margin (`stripFraction`, measured: the floating tab bar of an iPhone 18 Pro ends 19 pt above the bottom of its 874 pt
/// window, which has a 34 pt inset; measured in portrait on that phone only: landscape, iPad and the Duo are unmeasured, #893), so
/// the fir is small, and a window without a home indicator has no strip: no fir there (a
/// rule, the same on every screen of that device).
/// A function of the window's size and its bottom inset only, not of the screen, the keyboard or the text size, so it is the same
/// place on every screen and never moves with a push, a pop, a tab or a column. Pure, so the limits are tested.
nonisolated struct NoelFirLayout: Equatable, Sendable {
    /// The share of the bottom inset that is free below the bars (19 pt of 34 on an iPhone 18 Pro, measured).
    static let stripFraction: CGFloat = 0.55
    /// Width over height of the fir, and of the trimmed gift render (`derive.swift`: 241 × 256).
    static let firAspectRatio: CGFloat = 0.72
    static let giftAspectRatio: CGFloat = 241.0 / 256
    /// How far in from the pile's leading end the fir stands.
    static let pileInset: CGFloat = 8
    /// The gift's height in fractions of the fir's.
    static let giftShare: CGFloat = 0.3
    /// The gift stands this far in from the fir's leading edge, in fractions of the fir's width, left of the trunk.
    static let giftInset: CGFloat = 0.06

    /// The free strip below the bars for a window whose bottom inset is `bottomInset`.
    static func strip(bottomInset: CGFloat) -> CGFloat { bottomInset * stripFraction }

    /// The fir and the gift, in the window's coordinates (origin at its top leading corner, the home indicator's inset included).
    let fir: CGRect
    let gift: CGRect

    /// Nil without a free strip (no home indicator, or a size that is not one).
    init?(window: CGSize, bottomInset: CGFloat) {
        guard window.width.isFinite, window.height.isFinite, bottomInset.isFinite, window.width > 0, window.height > 0,
              bottomInset > 0 else { return nil }
        // One point short of the strip, so the fir's top never touches the bar's bottom edge.
        let height = Self.strip(bottomInset: bottomInset) - 1
        guard height > 0 else { return nil }
        let width = height * Self.firAspectRatio
        let pile = SnowPileLayout.bottomFrames(width: window.width, height: window.height, bottomInset: bottomInset).last
        let leading = pile.map { $0.minX + Self.pileInset } ?? window.width - 16 - width
        let x = max(0, min(leading, window.width - width))
        // Standing on the window's bottom edge, in front of the mound's back.
        fir = CGRect(x: x, y: window.height - height, width: width, height: height)
        let giftHeight = height * Self.giftShare
        gift = CGRect(
            x: fir.minX + width * Self.giftInset, y: window.height - giftHeight,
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

/// The one snowy fir and its gift of the window, drawn in the app-root overlay (`SeasonalDecorationsModifier`), over the screens and
/// under nothing else, in the strip below the bars (`NoelFirLayout`). It fills the window like `NoelBottomDrifts` (the safe area's
/// frame, plus the bottom inset), so no screen, keyboard or scroll can move it; the Noël overlay ignores the keyboard. The caller
/// hides it while a composer is open (THEMES.md §4 rule 5). Static, never touched, never read by VoiceOver (rules 1, 6, 8).
struct NoelFirLayer: View {
    var body: some View {
        GeometryReader { proxy in
            let bottomInset = proxy.safeAreaInsets.bottom
            let window = CGSize(width: proxy.size.width, height: proxy.size.height + bottomInset)
            if let layout = NoelFirLayout(window: window, bottomInset: bottomInset) {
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
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
