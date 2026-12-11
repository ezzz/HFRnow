import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing

/// #1846: under Legacy in dark, the « Luminosité du thème sombre » slider reaches the lists of Catégories, Favoris and the category
/// topics: background, row card and head rows, with legacy's floors 0, 12 and 20 (`Common.swift:833-843, 693-730` @ 87fe0d1c).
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

    /// A fill is drawn only under Legacy, in dark, in the standard dark style, off 100 % (head rows: at every value); else the system's.
    @Test func fillIsSetOnlyWhereLegacyDrawsIt() throws {
        for surface in ThemeAppearance.LegacyListSurface.allCases {
            #expect(appearance(brightness: 0.5).legacyListFill(surface, scheme: .dark) != nil)
            #expect(appearance(brightness: 1.5).legacyListFill(surface, scheme: .dark) != nil)
            // 100 % is the system's for the background and the card; the head rows keep their elevated fill.
            #expect((appearance(brightness: 1).legacyListFill(surface, scheme: .dark) != nil) == (surface == .elevatedRow))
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

    /// The head rows' fill (`LegacyHeadRow`) is the scaled elevated surface in dark, at 100 % too, the system's in light, and none
    /// under a gallery theme. Without the wiring (the system's colour in dark) the first two expectations fail.
    @Test func headRowsTakeTheScaledElevatedFill() throws {
        let dimmed = appearance(brightness: 0.5)
        let scaled = try #require(dimmed.legacyListFill(.elevatedRow, scheme: .dark))
        #expect(dimmed.legacyHeadFill(.dark) == scaled)
        #expect(dimmed.legacyHeadFill(.dark) != dimmed.legacyHeadBackground, "dark must not stay the system's colour")
        #expect(appearance(brightness: 1).legacyHeadFill(.dark) == appearance(brightness: 1).legacyListFill(.elevatedRow, scheme: .dark))
        #expect(dimmed.legacyHeadFill(.light) == dimmed.legacyHeadBackground)
        let theme = try #require(ThemeCatalog.bundled.themes.first { !$0.isLegacy })
        var gallery = dimmed
        gallery.themeVariants = theme.variants
        #expect(gallery.legacyHeadFill(.dark) == nil)
    }
}

/// #1846: the palette is wired where legacy sets it (`MainWindow.swift`, `Favorites.swift` @ 87fe0d1c) and nowhere else.
struct LegacyListPaletteSourceTests {
    private static let sources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "SwiftHFR")

    private static func text(_ file: String) throws -> String {
        try String(contentsOf: sources.appending(path: file), encoding: .utf8)
    }

    /// Catégories and the topic lists (category lists and Favoris) take the palette.
    @Test func categoryAndTopicListsTakeThePalette() throws {
        #expect(try Self.text("Navigation/ForumListView.swift").contains(".listLook(legacyPalette: true)"))
        #expect(try Self.text("Navigation/TopicListView.swift").contains(".listLook(legacyPalette: true)"))
    }

    /// Plus, Messages, search, Signets, quality alerts and the rest have no palette in legacy: no file but the two lists names it.
    @Test func otherScreensStayOnTheSystem() throws {
        let allowed: Set = [
            "Navigation/ForumListView.swift", "Navigation/TopicListView.swift", "Common/ListLook.swift",
            "Settings/ThemeAppearance+LegacyListPalette.swift"
        ]
        let enumerator = try #require(FileManager.default.enumerator(at: Self.sources, includingPropertiesForKeys: nil))
        let root = Self.sources.standardizedFileURL.path
        var offenders: [String] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let file = String(url.standardizedFileURL.path.dropFirst(root.count + 1))
            guard !allowed.contains(file) else { continue }
            let text = try String(contentsOf: url, encoding: .utf8)
            if text.contains("legacyPalette: true") { offenders.append(file) }
        }
        #expect(offenders.isEmpty, "a legacy palette outside Catégories and the topic lists: \(offenders.joined(separator: ", "))")
    }
}
