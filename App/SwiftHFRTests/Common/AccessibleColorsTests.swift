import Foundation
@testable import SwiftHFR
import Testing

struct AccessibleColorsTests {
    typealias Colors = AccessibleColors
    typealias RGB = AccessibleColors.RGB

    @Test func contrastMatchesWCAGReferenceValues() {
        #expect(Colors.contrast(.white, .black) == 21)
        #expect(Colors.contrast(.white, .white) == 1)
        // Rounded reference: #767676 on white is the classic 4.54:1.
        #expect(abs(Colors.contrast(RGB(red: 118, green: 118, blue: 118), .white) - 4.54) < 0.01)
    }

    @Test(arguments: [false, true])
    func badgeTextReadsOnItsFill(dark: Bool) {
        let ratio = Colors.contrast(Colors.rgb(.badgeText, dark: dark), Colors.rgb(.badgeFill, dark: dark))
        #expect(ratio >= 4.5)
    }

    @Test(arguments: [
        (false, RGB(red: 255, green: 255, blue: 255)), (false, RGB(red: 242, green: 242, blue: 247)),
        (true, RGB(red: 0, green: 0, blue: 0)), (true, RGB(red: 28, green: 28, blue: 30)),
        (true, RGB(red: 44, green: 44, blue: 46)), (true, RGB(red: 58, green: 58, blue: 60))
    ])
    func messageColoursReadOnTheCard(dark: Bool, card: RGB) {
        #expect(Colors.contrast(Colors.rgb(.errorText, dark: dark), card) >= 4.5)
    }

    /// The accent capsule of #646: white on the light cyan, 1.5:1. It is what the fixed fill replaces.
    @Test func theOldAccentCapsuleFailed() {
        #expect(Colors.contrast(.white, RGB(red: 89, green: 227, blue: 255)) < 2)
    }
}

extension AccessibleColors.RGB {
    /// WCAG 2.x relative luminance.
    fileprivate var luminance: Double {
        func linear(_ value: Int) -> Double {
            let channel = Double(value) / 255
            return channel <= 0.03928 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

extension AccessibleColors {
    /// WCAG contrast ratio of two colours, 1 to 21.
    fileprivate static func contrast(_ first: RGB, _ second: RGB) -> Double {
        let (lighter, darker) = (max(first.luminance, second.luminance), min(first.luminance, second.luminance))
        return (lighter + 0.05) / (darker + 0.05)
    }
}
