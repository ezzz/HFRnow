import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1659: the theme engine checks a row's text on every tint `RowTint` draws (`ThemeTokens.rowTints`); its copies of the colours,
/// weights and strengths must be the app's.
@MainActor
struct RowTintEngineTests {
    private func rgb(_ color: Color, dark: Bool) -> ThemeRGB {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
            .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let scaledRed: Int = Int((red * 255).rounded())
        let scaledGreen: Int = Int((green * 255).rounded())
        let scaledBlue: Int = Int((blue * 255).rounded())
        return ThemeRGB(red: scaledRed, green: scaledGreen, blue: scaledBlue)
    }

    @Test func theEnginesRowTintsAreTheAppsAccents() {
        let accents: [TopicRowCues.Accent] = [.superFavorite, .yellowFlag, .blueFlag, .redFlag]
        #expect(accents.count == ThemeTokens.rowTints.count)
        for (accent, tint) in zip(accents, ThemeTokens.rowTints) {
            #expect(rgb(accent.color, dark: false) == tint.light, "\(accent) light")
            #expect(rgb(accent.color, dark: true) == tint.dark, "\(accent) dark")
            #expect(accent.weight == tint.weight, "\(accent)")
        }
    }

    @Test func theEnginesStrengthsAreRowTints() {
        for (scheme, inLight) in [(ColorScheme.light, true), (.dark, false)] {
            let app = [ColorSchemeContrast.standard, .increased].map { RowTint.strength(scheme: scheme, contrast: $0) }
            let engine = ThemeTokens.rowTintStrengths(inLight: inLight)
            #expect(app.count == engine.count && zip(app, engine).allSatisfy { abs($0 - $1) < 1e-9 }, "\(scheme): \(app)")
        }
    }
}
