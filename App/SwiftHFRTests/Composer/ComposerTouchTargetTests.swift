import SwiftUI
@testable import SwiftHFR
import Testing
import UIKit

/// The laid-out frame of a hosted view and the window it sits in.
@MainActor
private final class Hosted {
    var frame: CGRect = .zero
    var window: UIWindow?
    var host: UIViewController?
}

/// #1156: every composer button has a hit region of at least 44 x 44 pt (HIG, Buttons), measured on the real buttons hosted in a
/// window, by their laid-out frame, which `minimumHitRegion()` makes the region.
///
/// Not covered: that `contentShape(.rect)` lets the transparent margin of a `.plain` button take taps, and the poll row's
/// negative padding. A hit test cannot show it in a unit-test host: the hosting view answers every point of the window with
/// itself, with or without the shape (probed, #1156), and a tap needs an XCUITest on a device or simulator (#893).
@MainActor
@Suite(.serialized)
struct ComposerTouchTargetTests {
    private static let minimum = ComposerHeader.hitSize

    private func host<Content: View>(
        _ content: Content, dynamicType: DynamicTypeSize = .large, percent: Int = 100
    ) async throws -> Hosted {
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let hosted = Hosted()
        let view = content
            .fixedSize()
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }, action: { hosted.frame = $0 })
            .appTypography(TextScale(percent: percent), density: .regular)
            // Outside `appTypography`, whose `ScaledFont` reads the size from the environment it is given (#1298).
            .environment(\.dynamicTypeSize, dynamicType)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.effectiveGeometry.coordinateSpace.bounds
        let controller = UIHostingController(rootView: view)
        window.rootViewController = controller
        window.isHidden = false
        hosted.window = window
        hosted.host = controller
        await until(every: .milliseconds(50)) {
            window.layoutIfNeeded()
            return hosted.frame != .zero
        }
        return hosted
    }

    nonisolated private static let pollCases: [(DynamicTypeSize, Int)] =
        [(.large, 100), (.accessibility5, 100), (.xSmall, 100), (.large, 70), (.xxxLarge, 100)]

    /// The ⊖ takes its own glyph's room in the row (the text field keeps its width) at every text size, and its region (the
    /// glyph plus the overhang each side) is 44 pt at least; a glyph wider than 44 pt has no overhang.
    @Test(arguments: pollCases)
    func thePollAnswerRemoveButtonKeepsItsLayoutAndHasA44PointRegion(size: DynamicTypeSize, percent: Int) async throws {
        let glyph = try await host(Image(systemName: "minus.circle.fill"), dynamicType: size, percent: percent).frame
        let hosted = try await host(PollAnswerRemoveButton(number: 3) {}, dynamicType: size, percent: percent)
        #expect(abs(hosted.frame.width - glyph.width) < 0.5 && abs(hosted.frame.height - glyph.height) < 0.5,
                "layout \(hosted.frame.size) against the glyph's \(glyph.size)")
        for side in [glyph.width, glyph.height] {
            let overhang = PollAnswerRemoveButton.overhang(of: side)
            #expect(abs(overhang - max(0, (Self.minimum - side) / 2)) < 0.01, "overhang \(overhang) for a glyph of \(side)")
            #expect(side + 2 * overhang >= Self.minimum - 0.01, "region \(side + 2 * overhang)")
            if side > Self.minimum { #expect(overhang == 0, "a glyph of \(side) needs no overhang") }
        }
    }

    /// The glyph stays in the middle of its region (#1308): the overhang is the same on both sides, so none of it moves the ⊖ onto
    /// the answer field.
    @Test(arguments: pollCases)
    func thePollAnswerRemoveGlyphStaysCentredInItsButton(size: DynamicTypeSize, percent: Int) async throws {
        var glyph = CGRect.zero
        let button = PollAnswerRemoveButton(number: 3, action: {}, onGlyphFrame: { glyph = $0 })
        let hosted = try await host(button, dynamicType: size, percent: percent)
        await until(every: .milliseconds(50)) {
            hosted.window?.layoutIfNeeded()
            return glyph != .zero
        }
        #expect(glyph != .zero, "the glyph was never laid out")
        #expect(abs(glyph.midX - hosted.frame.midX) < 0.5 && abs(glyph.midY - hosted.frame.midY) < 0.5,
                "glyph \(glyph) in a layout of \(hosted.frame)")
    }

    /// The five cases really reach the glyph: five different sizes, and accessibility5 runs the overhang-0 branch (#1298).
    @Test func thePollAnswerCasesMeasureFiveGlyphSizesAndAccessibility5ExceedsTheRegion() async throws {
        var sizes: [CGFloat] = []
        for (size, percent) in Self.pollCases {
            let glyph = try await host(Image(systemName: "minus.circle.fill"), dynamicType: size, percent: percent).frame
            sizes.append(glyph.width)
            if size == .accessibility5 { #expect(glyph.width > Self.minimum, "accessibility5 glyph \(glyph.width)") }
        }
        #expect(Set(sizes.map { ($0 * 100).rounded() }).count == Self.pollCases.count, "glyph widths \(sizes)")
    }

    /// The control row's and the formatting toolbar's cells: legacy's bar clamps the hit region too (compact density and the
    /// 70 % text size gave 40 and 28 pt).
    @Test(arguments: [(ListDensity.compact, 100), (.regular, 70), (.compact, 70), (.regular, 100)])
    func theControlRowCellIsAtLeast44Points(density: ListDensity, percent: Int) {
        let metrics = ComposerBarMetrics(density: density, scale: TextScale(percent: percent))
        let cell = ComposerControlRow.hitCell(metrics.cellSize)
        #expect(cell >= Self.minimum, "\(density) \(percent) %: \(cell)")
    }

    /// The look stays: the header's circles (close, drafts, send) are still drawn at legacy's cell.
    @Test(arguments: [(ListDensity.compact, 100), (.regular, 70), (.compact, 70)])
    func theHeaderCirclesKeepLegacysSize(density: ListDensity, percent: Int) {
        let metrics = ComposerBarMetrics(density: density, scale: TextScale(percent: percent))
        let size = ComposerToolSize(metrics: metrics)
        #expect(size.diameter == metrics.cellSize)
        #expect(size.cell == metrics.cellSize)
    }
}
