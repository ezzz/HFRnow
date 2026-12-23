import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1683 (operator, 2026-12-07): the smiley cells sit on a distinct background: white cells on the grouped background in light,
/// the system's elevated card (never white) in dark, and an edge with Increase Contrast. Both appearances, both contrasts.
@MainActor
struct SmileyCellLookTests {
    private struct RGBA: Equatable {
        var red = 0.0, green = 0.0, blue = 0.0, alpha = 0.0

        // Isolated: the iOS 26 SDK's `UIMutableTraits` is main-actor bound, and a nested type does not take its suite's actor (#1740).
        @MainActor init(_ color: UIColor, dark: Bool, increased: Bool) {
            let traits = UITraitCollection {
                $0.userInterfaceStyle = dark ? .dark : .light
                $0.accessibilityContrast = increased ? .high : .normal
            }
            var redValue: CGFloat = 0, greenValue: CGFloat = 0, blueValue: CGFloat = 0, alphaValue: CGFloat = 0
            color.resolvedColor(with: traits).getRed(&redValue, green: &greenValue, blue: &blueValue, alpha: &alphaValue)
            red = Double(redValue)
            green = Double(greenValue)
            blue = Double(blueValue)
            alpha = Double(alphaValue)
        }

        /// WCAG contrast ratio of this colour on `page`.
        func ratio(on page: RGBA) -> Double {
            ThemeColor(red: red, green: green, blue: blue).contrast(with: ThemeColor(red: page.red, green: page.green, blue: page.blue))
        }

        var isWhite: Bool { red > 0.99 && green > 0.99 && blue > 0.99 }
        func sameColor(as other: RGBA) -> Bool {
            abs(red - other.red) < 0.004 && abs(green - other.green) < 0.004 && abs(blue - other.blue) < 0.004
        }
    }

    /// The project's card threshold (#1456): a card's contrast ratio on its page.
    private static let cardThreshold = 1.10

    /// The cell stands apart from what it sits on, by contrast ratio and not by a bare difference: its colour reaches the card
    /// threshold on the page, or it has an opaque edge holding 3:1 (WCAG 1.4.11, the outline rule of #1456); never white in dark.
    @Test(arguments: [false, true])
    func aCellStandsApartAndIsNeverWhiteInDark(dark: Bool) {
        let look = SmileyCellLook.resolve(contrast: .standard)
        let fill = RGBA(look.fill, dark: dark, increased: false)
        let page = RGBA(look.page, dark: dark, increased: false)
        #expect(!(dark && fill.isWhite), "a white cell in a dark appearance")
        let edge = look.edge.map { RGBA($0, dark: dark, increased: false) }
        let edgeHolds = (edge?.alpha ?? 0) > 0.99 && (edge?.ratio(on: page) ?? 0) >= 3
        let ratio = fill.ratio(on: page)
        #expect(ratio >= Self.cardThreshold || edgeHolds, "dark=\(dark): the cell is \(ratio):1 on its page, no edge")
    }

    /// With Increase Contrast the look draws an opaque edge that holds 3:1 on the page (WCAG 1.4.11).
    @Test(arguments: [false, true])
    func increaseContrastDrawsAnEdgeThatHolds3To1(dark: Bool) throws {
        let look = SmileyCellLook.resolve(contrast: .increased)
        let edge = RGBA(try #require(look.edge, "dark=\(dark): no edge"), dark: dark, increased: true)
        let page = RGBA(look.page, dark: dark, increased: true)
        #expect(edge.alpha > 0.99, "dark=\(dark): the edge is not opaque")
        #expect(edge.ratio(on: page) >= 3, "dark=\(dark): the edge is \(edge.ratio(on: page)):1 on the page")
    }

    /// Light: white cells on the grouped background, which the picker paints.
    @Test func lightIsWhiteCellsOnTheGroupedBackground() {
        let look = SmileyCellLook.resolve(contrast: .standard)
        #expect(RGBA(look.fill, dark: false, increased: false).isWhite)
        let page = RGBA(look.page, dark: false, increased: false)
        #expect(!page.isWhite && page.sameColor(as: RGBA(.systemGroupedBackground, dark: false, increased: false)))
        #expect(look.edge == nil)
    }

    /// Dark: the system's elevated card on the grouped (black) background, not white.
    @Test func darkIsTheSystemCardOnTheGroupedBackground() {
        let look = SmileyCellLook.resolve(contrast: .standard)
        let fill = RGBA(look.fill, dark: true, increased: false)
        #expect(!fill.isWhite)
        #expect(fill.sameColor(as: RGBA(.secondarySystemGroupedBackground, dark: true, increased: false)))
    }
}
