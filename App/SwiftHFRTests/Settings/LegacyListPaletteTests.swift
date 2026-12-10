import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing

/// #1846: under Legacy in dark, the « Luminosité du thème sombre » slider reaches the lists of Catégories, Favoris and the category
/// topics: background, row card and head rows, with legacy's floors 0, 12 and 20 (`Common.swift:833-845, 693-730` @ 87fe0d1c).
@MainActor
struct LegacyListPaletteTests {
    private func appearance(brightness: Double) -> ThemeAppearance {
        var appearance = ThemeAppearance.standard
        appearance.darkBrightness = brightness
        return appearance
    }

    /// The system's dark grouped surfaces, as `UIColor` resolves them: the test reads the values it scales, not constants of its own.
    private func system(_ surface: ThemeAppearance.LegacyListSurface) -> ThemeColor {
        let dark = surface.systemColor.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
        var (red, green, blue, alpha) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        dark.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return ThemeColor(red: Double(red), green: Double(green), blue: Double(blue), alpha: Double(alpha))
    }

    /// Each surface is `multiplier × (brightness − floor) + floor`, floors 0 / 12 / 20 of 255, at 0 %, 100 % and 150 %.
    @Test(arguments: [0.0, 1.0, 1.5])
    func surfacesFollowLegacysFormula(multiplier: Double) {
        let appearance = appearance(brightness: multiplier)
        for (surface, level) in [(ThemeAppearance.LegacyListSurface.background, 0.0), (.row, 12), (.elevatedRow, 20)] {
            let base = system(surface)
            let adjusted = appearance.legacyDarkSurface(surface, systemDark: base)
            let floor = level / 255
            let expected = min(max(multiplier * (base.hsb.brightness - floor) + floor, 0), 1)
            #expect(surface.minimumWhiteLevel == level)
            #expect(abs(adjusted.hsb.brightness - expected) < 0.0001, "\(surface) at \(multiplier)")
        }
    }

    /// At 0 % the row and the head row do not go to black but stay at their floor; the background (floor 0) does.
    @Test func zeroPercentKeepsTheFloors() {
        let appearance = appearance(brightness: 0)
        #expect(abs(appearance.legacyDarkSurface(.row, systemDark: system(.row)).hsb.brightness - 12.0 / 255) < 0.0001)
        #expect(abs(appearance.legacyDarkSurface(.elevatedRow, systemDark: system(.elevatedRow)).hsb.brightness - 20.0 / 255) < 0.0001)
        #expect(appearance.legacyDarkSurface(.background, systemDark: system(.background)).hsb.brightness == 0)
    }

    /// 150 % lifts the cards above the system's, never past white.
    @Test func fullBrightnessLiftsTheCards() {
        let appearance = appearance(brightness: 1.5)
        let row = appearance.legacyDarkSurface(.row, systemDark: system(.row)).hsb.brightness
        #expect(row > system(.row).hsb.brightness)
        #expect(row <= 1)
    }

    /// A fill is drawn only under Legacy, in dark, in the standard dark style, off 100 %; everywhere else the system's stays.
    @Test func fillIsSetOnlyWhereLegacyDrawsIt() throws {
        for surface in ThemeAppearance.LegacyListSurface.allCases {
            #expect(appearance(brightness: 0.5).legacyListFill(surface, scheme: .dark) != nil)
            #expect(appearance(brightness: 1.5).legacyListFill(surface, scheme: .dark) != nil)
            #expect(appearance(brightness: 1).legacyListFill(surface, scheme: .dark) == nil, "100 % is the system's")
            #expect(appearance(brightness: 0.5).legacyListFill(surface, scheme: .light) == nil)
            for style in [DarkStyle.darker, .oled] {
                var other = appearance(brightness: 0.5)
                other.darkStyle = style
                #expect(other.legacyListFill(surface, scheme: .dark) == nil)
            }
            let theme = try #require(ThemeCatalog.bundled.themes.first { !$0.isLegacy })
            var gallery = appearance(brightness: 0.5)
            gallery.themeVariants = theme.variants
            #expect(gallery.legacyListFill(surface, scheme: .dark) == nil)
        }
    }
}
