import HFRModels
import SwiftUI
import UIKit

/// Text and badge colours held at WCAG 4.5:1 on the backgrounds they sit on, in light and dark (LOT-162, #646).
///
/// The system accent, red and orange measure 1.5 to 3.6:1 as text on the list cards, so a capsule or a message in those colours
/// uses these fixed values instead. They are plain RGB so the tests compute the ratios, not eyeball them.
enum AccessibleColors {
    /// An sRGB colour, 0 to 255 per channel.
    struct RGB: Equatable {
        let red: Int
        let green: Int
        let blue: Int

        static let white = RGB(red: 255, green: 255, blue: 255)
        static let black = RGB(red: 0, green: 0, blue: 0)
    }

    enum Role: CaseIterable {
        /// A count capsule's fill; its text is `badgeText`.
        case badgeFill
        case badgeText
        /// A failure message, session-expired state or destructive entry written as text.
        case errorText
    }

    /// The colour of `role` in light or dark.
    static func rgb(_ role: Role, dark: Bool) -> RGB {
        switch (role, dark) {
        case (.badgeFill, false): RGB(red: 90, green: 90, blue: 96)
        case (.badgeFill, true): RGB(red: 209, green: 209, blue: 214)
        case (.badgeText, false): .white
        case (.badgeText, true): .black
        case (.errorText, false): RGB(red: 176, green: 0, blue: 32)
        case (.errorText, true): RGB(red: 255, green: 130, blue: 122)
        }
    }

    /// `rgb(_:dark:)` as a dynamic colour.
    static func color(_ role: Role) -> Color {
        Color(uiColor: UIColor { traits in
            let value = rgb(role, dark: traits.userInterfaceStyle == .dark)
            return UIColor(red: Double(value.red) / 255, green: Double(value.green) / 255, blue: Double(value.blue) / 255, alpha: 1)
        })
    }

    static var errorText: Color { color(.errorText) }
}

/// A label whose icon carries the colour and whose text stays in the primary colour, so a coloured message keeps its contrast.
struct StatusLabel: View {
    let text: String
    let symbol: String
    let tint: AnyShapeStyle

    /// `tint` colours the icon only: a colour, or a style such as `AccessibleColors.errorText` (#1659).
    init(text: String, symbol: String, tint: some ShapeStyle) {
        self.text = text
        self.symbol = symbol
        self.tint = AnyShapeStyle(tint)
    }

    var body: some View {
        Label { Text(text) } icon: { Image(systemName: symbol).foregroundStyle(tint) }
    }
}
