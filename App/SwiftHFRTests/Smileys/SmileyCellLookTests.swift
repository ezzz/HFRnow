import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1683 (operator, 2026-12-07): the smiley cells sit on a distinct background coloured by the theme: white cells on the grouped
/// background in Legacy's light, the theme's own elevated colour (its card, never white) in a dark or coloured theme, and an edge
/// with Increase Contrast. Every bundled theme, both appearances, both contrasts.
@MainActor
struct SmileyCellLookTests {
    private struct RGBA: Equatable {
        var red = 0.0, green = 0.0, blue = 0.0, alpha = 0.0

        init(_ color: UIColor, dark: Bool, increased: Bool) {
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

    /// Every look a user can have: Legacy in each light and dark style, and each bundled gallery theme.
    private var appearances: [(name: String, appearance: ThemeAppearance)] {
        var result: [(name: String, appearance: ThemeAppearance)] = []
        for light in LightStyle.allCases {
            for dark in DarkStyle.allCases {
                var legacy = ThemeAppearance.standard
                legacy.lightStyle = light
                legacy.darkStyle = dark
                result.append((name: "legacy \(light) \(dark)", appearance: legacy))
            }
        }
        for theme in ThemeCatalog.bundled.themes where theme.variants != nil {
            var themed = ThemeAppearance.standard
            themed.themeVariants = theme.variants
            result.append((name: theme.id, appearance: themed))
        }
        return result
    }

    @Test func everyBundledThemeIsCovered() {
        let ids = appearances.map(\.name)
        #expect(ThemeCatalog.bundled.rejections.isEmpty)
        #expect(ids.contains("retro-5250") && ids.contains("swift") && ids.contains("noel-abuse"), "\(ids)")
        let themed = ThemeCatalog.bundled.themes.filter { $0.variants != nil }.count
        #expect(ids.count == LightStyle.allCases.count * DarkStyle.allCases.count + themed)
    }

    /// The cell stands apart from what it sits on in every look and appearance, by contrast ratio and not by a bare difference: its
    /// colour reaches the project's card threshold on the page (`ThemeTokens.groupOutlineThreshold`, 1.10; « Doux »'s warm card is
    /// 1.055 on its page, which #1221 accepted for its lists, so 1.05), or it has an opaque edge holding 3:1 (WCAG 1.4.11, the
    /// outline rule of #1456); never white in a dark appearance.
    @Test(arguments: [false, true])
    func aCellStandsApartAndIsNeverWhiteInDark(dark: Bool) {
        let scheme: ColorScheme = dark ? .dark : .light
        for (name, appearance) in appearances {
            let look = SmileyCellLook.resolve(appearance, scheme: scheme, contrast: .standard)
            let fill = RGBA(look.fill, dark: dark, increased: false)
            let page = RGBA(look.page, dark: dark, increased: false)
            #expect(!(dark && fill.isWhite), "\(name): a white cell in a dark appearance")
            let edge = look.edge.map { RGBA($0, dark: dark, increased: false) }
            let floor = name.contains("doux") ? 1.05 : ThemeTokens.groupOutlineThreshold
            let edgeHolds = (edge?.alpha ?? 0) > 0.99 && (edge?.ratio(on: page) ?? 0) >= 3
            let ratio = fill.ratio(on: page)
            #expect(ratio >= floor || edgeHolds, "\(name) \(scheme): the cell is \(ratio):1 on its page, no edge")
        }
    }

    /// With Increase Contrast every look draws an opaque edge that holds 3:1 on the page (WCAG 1.4.11): Swift light's separator
    /// was 1.08:1 there, which the first version of the look drew.
    @Test(arguments: [false, true])
    func increaseContrastDrawsAnEdgeThatHolds3To1(dark: Bool) throws {
        let scheme: ColorScheme = dark ? .dark : .light
        for (name, appearance) in appearances {
            let look = SmileyCellLook.resolve(appearance, scheme: scheme, contrast: .increased)
            let edge = RGBA(try #require(look.edge, "\(name) \(scheme): no edge"), dark: dark, increased: true)
            let page = RGBA(look.page, dark: dark, increased: true)
            #expect(edge.alpha > 0.99, "\(name) \(scheme): the edge is not opaque")
            #expect(edge.ratio(on: page) >= 3, "\(name) \(scheme): the edge is \(edge.ratio(on: page)):1 on the page")
        }
    }

    // MARK: Legacy

    /// Legacy's light: white cells on the grouped background, which the picker paints (the screen paints none).
    @Test func legacyLightIsWhiteCellsOnTheGroupedBackground() {
        let look = SmileyCellLook.resolve(.standard, scheme: .light, contrast: .standard)
        #expect(RGBA(look.fill, dark: false, increased: false).isWhite)
        let page = RGBA(look.page, dark: false, increased: false)
        #expect(!page.isWhite && page.sameColor(as: RGBA(.systemGroupedBackground, dark: false, increased: false)))
        #expect(look.paintsPage)
        #expect(look.edge == nil)
    }

    /// Legacy's dark: the system's elevated card on the grouped (black) background, not white.
    @Test func legacyDarkIsTheSystemCardOnTheGroupedBackground() {
        let look = SmileyCellLook.resolve(.standard, scheme: .dark, contrast: .standard)
        let fill = RGBA(look.fill, dark: true, increased: false)
        #expect(!fill.isWhite)
        #expect(fill.sameColor(as: RGBA(.secondarySystemGroupedBackground, dark: true, increased: false)))
        #expect(look.paintsPage)
    }

    /// The darker and OLED styles paint the screen in dark, so the picker paints nothing there, and nothing but the system's
    /// grouped background in light.
    @Test(arguments: [DarkStyle.darker, .oled])
    func theDarkStylesPaintTheirOwnPageInDarkOnly(style: DarkStyle) {
        var appearance = ThemeAppearance.standard
        appearance.darkStyle = style
        let dark = SmileyCellLook.resolve(appearance, scheme: .dark, contrast: .standard)
        #expect(!dark.paintsPage)
        let expected = RGBA(appearance.darkScreenBackground?.uiColor ?? .black, dark: true, increased: false)
        #expect(RGBA(dark.page, dark: true, increased: false).sameColor(as: expected))
        #expect(SmileyCellLook.resolve(appearance, scheme: .light, contrast: .standard).paintsPage)
    }

    /// « Doux »: the warm card on the warm page in light (the lists' own rule), the system's card in dark.
    @Test func douxIsItsWarmCardInLightAndTheSystemsInDark() {
        var appearance = ThemeAppearance.standard
        appearance.lightStyle = .doux
        let light = SmileyCellLook.resolve(appearance, scheme: .light, contrast: .standard)
        let warm = RGBA(ThemeAppearance.douxRow.uiColor, dark: false, increased: false)
        #expect(RGBA(light.fill, dark: false, increased: false).sameColor(as: warm))
        #expect(!light.paintsPage)
        let dark = SmileyCellLook.resolve(appearance, scheme: .dark, contrast: .standard)
        let card = RGBA(.secondarySystemGroupedBackground, dark: true, increased: false)
        #expect(RGBA(dark.fill, dark: true, increased: false).sameColor(as: card))
    }

    // MARK: Gallery themes

    /// A theme's cell is its `surface` on its `background`, which its screen paints: the picker paints nothing, and the cell is
    /// not the system's grey or white.
    @Test(arguments: [false, true])
    func aThemeUsesItsOwnSurfaceOnItsBackground(dark: Bool) throws {
        for theme in ThemeCatalog.bundled.themes where theme.variants != nil {
            var appearance = ThemeAppearance.standard
            appearance.themeVariants = theme.variants
            let look = SmileyCellLook.resolve(appearance, scheme: dark ? .dark : .light, contrast: .standard)
            let surface = try #require(appearance.themeColor(\.surface))
            let background = try #require(appearance.themeColor(\.background))
            let cell = RGBA(look.fill, dark: dark, increased: false), page = RGBA(look.page, dark: dark, increased: false)
            #expect(cell.sameColor(as: RGBA(surface, dark: dark, increased: false)), "\(theme.id)")
            #expect(page.sameColor(as: RGBA(background, dark: dark, increased: false)), "\(theme.id)")
            #expect(!look.paintsPage, "\(theme.id)")
        }
    }

    /// Rétro 5250's cell is the page's black: its group outline is what tells the cells apart, and the picker draws it.
    @Test func aFlatThemeDrawsItsOutlineEvenAtStandardContrast() throws {
        let retro = try #require(ThemeCatalog.bundled.themes.first { $0.id == "retro-5250" })
        var appearance = ThemeAppearance.standard
        appearance.themeVariants = retro.variants
        let look = SmileyCellLook.resolve(appearance, scheme: .dark, contrast: .standard)
        let edge = try #require(look.edge)
        #expect(RGBA(edge, dark: true, increased: false).alpha > 0.99)
    }

    /// A theme whose card stands out draws no edge at standard contrast (its outline token is clear).
    @Test func aThemeWhoseCardStandsOutDrawsNoEdgeAtStandardContrast() throws {
        let swift = try #require(ThemeCatalog.bundled.themes.first { $0.id == "swift" })
        var appearance = ThemeAppearance.standard
        appearance.themeVariants = swift.variants
        for dark in [false, true] {
            let look = SmileyCellLook.resolve(appearance, scheme: dark ? .dark : .light, contrast: .standard)
            let edge = look.edge.map { RGBA($0, dark: dark, increased: false) }
            #expect((edge?.alpha ?? 0) < 0.01, "swift \(dark ? "dark" : "light")")
        }
    }
}
