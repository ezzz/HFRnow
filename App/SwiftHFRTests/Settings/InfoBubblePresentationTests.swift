@testable import SwiftHFR
import SwiftUI
import Testing

/// #1457: the ⓘ bubble's size and place in a window (replacing #1181's sheet on compact width).
struct InfoBubblePresentationTests {
    private static let portrait = InfoBubbleGeometry(
        window: CGSize(width: 402, height: 874), safeArea: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
    )
    private static let iPadLandscape = InfoBubbleGeometry(
        window: CGSize(width: 1376, height: 1032), safeArea: EdgeInsets(top: 24, leading: 0, bottom: 20, trailing: 0)
    )
    /// An ⓘ at the trailing end of a row.
    private static func anchor(y: CGFloat) -> CGRect { CGRect(x: 360, y: y, width: 22, height: 22) }

    @Test func theWidthIsThreeQuartersOfAPhoneAndAReadableMeasureOnAnIPad() {
        #expect(Self.portrait.width == 402 * 0.75)
        #expect(Self.iPadLandscape.width == InfoBubbleGeometry.readableWidth)
        #expect(Self.iPadLandscape.width <= 1376 * 0.75)
    }

    @Test func theMaximumHeightIsTheSafeHeight() {
        #expect(Self.portrait.maximumHeight == 874 - 62 - 34 - 2 * InfoBubbleGeometry.margin)
    }

    @Test func theBubbleOpensUnderItsInfoButtonWhenItFits() {
        let size = CGSize(width: 301, height: 200)
        let origin = Self.portrait.origin(for: size, anchor: Self.anchor(y: 200))
        #expect(origin.y == 222 + InfoBubbleGeometry.margin)
        // Trailing edge on the ⓘ's.
        #expect(origin.x + size.width == 382)
    }

    @Test func theBubbleOpensAboveItsInfoButtonNearTheBottom() {
        let size = CGSize(width: 301, height: 200)
        let origin = Self.portrait.origin(for: size, anchor: Self.anchor(y: 760))
        #expect(origin.y + size.height == 760 - InfoBubbleGeometry.margin)
    }

    @Test func aTallBubbleStaysInsideTheSafeArea() {
        let size = CGSize(width: 301, height: 700)
        let origin = Self.portrait.origin(for: size, anchor: Self.anchor(y: 420))
        #expect(origin.y >= 62 + InfoBubbleGeometry.margin)
        #expect(origin.y + size.height <= 874 - 34 - InfoBubbleGeometry.margin)
        #expect(origin.x >= InfoBubbleGeometry.margin)
    }
}
