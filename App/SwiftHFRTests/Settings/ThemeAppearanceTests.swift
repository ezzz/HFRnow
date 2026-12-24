import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The colour rules ported from legacy (LOT-121): the accent of a hue, the dark brightness formula and the reader's variables.
struct ThemeAppearanceTests {
    private func close(_ lhs: ThemeColor, _ rhs: ThemeColor, tolerance: Double = 0.002) -> Bool {
        abs(lhs.red - rhs.red) < tolerance && abs(lhs.green - rhs.green) < tolerance && abs(lhs.blue - rhs.blue) < tolerance
            && abs(lhs.alpha - rhs.alpha) < tolerance
    }

    @Test(arguments: [0.0, 0.1, 190.0 / 360.0, 0.33, 0.5, 0.66, 0.8, 0.999, 1.0])
    func hueColoursMatchUIKit(hue: Double) {
        for (saturation, brightness) in [(0.65, 1.0), (0.70, 0.95), (0.3, 0.2)] {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            UIColor(hue: hue, saturation: saturation, brightness: brightness, alpha: 1)
                .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            let ours = ThemeColor(hue: hue, saturation: saturation, brightness: brightness)
            #expect(close(ours, ThemeColor(red: red, green: green, blue: blue, alpha: alpha)), "\(hue) \(saturation) \(brightness)")
            // And back: the slider shows the hue it wrote (1 and 0 are the same hue).
            #expect(abs(ours.hsb.hue - hue.truncatingRemainder(dividingBy: 1)) < 0.001)
        }
    }

    @Test func theDefaultAccentIsTheLegacyCyan() {
        // UIColor(hue: 190/360, saturation: 0.65, brightness: 1) and (…, 0.70, 0.95): `Common.swift:514-520` at 21173e77.
        #expect(ThemeAppearance.standard.dayAccent.cssRGB == "rgb(89, 227, 255)")
        #expect(ThemeAppearance.standard.nightAccent.cssRGB == "rgb(73, 214, 242)")
    }

    @Test func darkBrightnessScalesAboveTheMinimumAsLegacyDid() {
        let grey = ThemeColor(hex: 0x1C1C1E)
        var appearance = ThemeAppearance.standard
        #expect(close(appearance.adjustedDark(grey), grey))
        appearance.darkBrightness = 0
        #expect(appearance.adjustedDark(grey).hsb.brightness == 0)
        // With a floor of 20/255 the colour goes down to the floor, not to black (`withMin:20.0`, ThemeColors.m:512).
        #expect(abs(appearance.adjustedDark(grey, minimumWhiteLevel: 20).hsb.brightness - 20.0 / 255) < 1e-9)
        appearance.darkBrightness = 1.5
        #expect(abs(appearance.adjustedDark(grey).hsb.brightness - 1.5 * grey.hsb.brightness) < 1e-9)
        // Capped at 1.5, as the slider.
        appearance.darkBrightness = 3
        #expect(abs(appearance.adjustedDark(grey).hsb.brightness - 1.5 * grey.hsb.brightness) < 1e-9)
    }

    @Test func theReaderGetsBothAccentsAndTheScaledDarkSurfaces() {
        var appearance = ThemeAppearance.standard
        appearance.darkBrightness = 1.5
        let variables = Dictionary(uniqueKeysWithValues: appearance.readerVariables.map { ($0.name, $0.value) })
        #expect(variables["--app-action-light"] == "rgb(89, 227, 255)")
        #expect(variables["--app-action-dark"] == "rgb(73, 214, 242)")
        // Legacy's grey (#1210): the page and its quote surface are capped at 100 % (no headroom for secondary
        // text); only its separator follows the slider above 100 %.
        #expect(variables["--app-dark-background"] == "rgb(46, 47, 51)")
        #expect(variables["--app-dark-quote-background"] == "rgb(38, 40, 47)")
        #expect(variables["--app-dark-separator"] == appearance.adjustedDark(ThemeColor(hex: 0x4A4B50)).cssRGB)
        #expect(variables.count == 13)
    }

    /// #1713: legacy's love defaults, the colours `reader.css` had fixed: hsb(0.9, 0.1, 1) and hsb(0.9, 0.9, 0.3), their border at full
    /// saturation and brightness.
    @Test func theDefaultLoveColoursAreLegacys() {
        let variables = Dictionary(uniqueKeysWithValues: ThemeAppearance.standard.readerVariables.map { ($0.name, $0.value) })
        #expect(variables["--app-love-light"] == "rgb(255, 230, 245)")
        #expect(variables["--app-love-dark"] == "rgb(77, 8, 49)")
        #expect(variables["--app-love-border-light"] == "rgb(255, 0, 153)")
        #expect(variables["--app-love-border-dark"] == "rgb(255, 0, 153)")
    }

    /// The reader gets the stored love colours, each variant with its own border (`MessagesView.swift:2849-2851` @ 87fe0d1c), opaque and
    /// whatever the dark brightness. A grey has hue 0, so its border is red, as `UIColor.getHue` gives legacy.
    @Test func theReaderGetsTheChosenLoveColoursAndTheirBorders() {
        var appearance = ThemeAppearance.standard
        appearance.darkBrightness = 0
        appearance.dayLove = ThemeColor(red: 0.8, green: 1, blue: 0.8, alpha: 0.5)
        appearance.nightLove = ThemeColor(red: 0.2, green: 0.2, blue: 0.2)
        let variables = Dictionary(uniqueKeysWithValues: appearance.readerVariables.map { ($0.name, $0.value) })
        #expect(variables["--app-love-light"] == "rgb(204, 255, 204)")
        #expect(variables["--app-love-border-light"] == "rgb(0, 255, 0)")
        #expect(variables["--app-love-dark"] == "rgb(51, 51, 51)")
        #expect(variables["--app-love-border-dark"] == "rgb(255, 0, 0)")
        #expect(appearance.readerLinkVariables.map(\.value) == {
            var links = ThemeAppearance.standard
            links.darkBrightness = 0
            return links.readerLinkVariables.map(\.value)
        }())
    }

    /// #1845: the classic header's dark grey is `adjustedSurfaceColor(rgb(30, 31, 34))` (`Common.swift:875-892` @ 87fe0d1c): the slider
    /// multiplies its brightness. Above 100 % it stops, as the page does (`readerSurface`).
    @Test(arguments: [
        (0.0, "rgb(0, 0, 0)"), (0.6, "rgb(18, 19, 20)"), (1.0, "rgb(30, 31, 34)"), (1.2, "rgb(30, 31, 34)"),
        (1.5, "rgb(30, 31, 34)")
    ])
    func theClassicHeaderFollowsTheDarkBrightnessAsLegacy(brightness: Double, expected: String) {
        var appearance = ThemeAppearance.standard
        appearance.darkBrightness = brightness
        let variables = Dictionary(uniqueKeysWithValues: appearance.readerVariables.map { ($0.name, $0.value) })
        #expect(variables["--app-dark-classic-header"] == expected)
    }

    /// Legacy's header is darker than its message background at every position but 0 %, where both are black (rgb(30, 31, 34) and
    /// rgb(36, 37, 41), scaled together): the band never melts into the page.
    @Test(arguments: [0.25, 0.6, 1.0, 1.2, 1.5])
    func theClassicHeaderStaysDarkerThanThePage(brightness: Double) throws {
        var appearance = ThemeAppearance.standard
        appearance.darkBrightness = brightness
        func red(_ name: String) throws -> Double {
            let value = try #require(appearance.readerVariables.first { $0.name == name }?.value)
            return try #require(Double(value.dropFirst(4).prefix { $0 != "," }))
        }
        let (header, page) = (try red("--app-dark-classic-header"), try red("--app-dark-background"))
        // 30 / 46 of the page's grey, 30 / 36 in legacy.
        #expect(header < page * 0.75, "header \(header), page \(page)")
    }

    @Test func theReaderScriptOnlyEverWritesFormattedColours() {
        let script = ThemeAppearance.standard.readerScript
        // A function run at once: nothing declared at the top level of the shared reader world.
        #expect(script.hasPrefix("(() => { const s = document.documentElement.style; "))
        #expect(script.hasSuffix(" })();"))
        #expect(script.contains("s.setProperty('--app-action-light', 'rgb(89, 227, 255)');"))
        // Nothing but the thirteen setters between the prefix and the closing: no page text can reach it. #1900: no theme attribute,
        // header tint or light-style variable is set or removed any more.
        let statements = script.split(separator: ";").dropFirst().dropLast()
        let setters = statements.filter { $0.contains("s.setProperty(") }
        #expect(setters.count == 13)
        #expect(setters.allSatisfy { $0.contains("s.setProperty('--app-") && $0.contains("'rgb(") })
        #expect(setters.count == statements.count)
        #expect(!script.contains("data-app-theme") && !script.contains("removeProperty"))
    }

    @Test @MainActor func theNativeAccentFollowsTheVariant() {
        let appearance = ThemeAppearance(
            dayAccent: ThemeColor(red: 1, green: 0, blue: 0), nightAccent: ThemeColor(red: 0, green: 0, blue: 1), darkBrightness: 1
        )
        let color = UIColor(appearance.accentColor)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        #expect(red > 0.99 && blue < 0.01)
        color.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        #expect(blue > 0.99 && red < 0.01)
    }

    /// #1210: the dark page is legacy's grey, not pure black: `body.ios7 { background: rgba(46, 47, 51, 1) }` and
    /// `.message .content { background: rgba(46, 47, 51, 1) }` (`style-liste-dark.css:263-266, 563-564` @ 87fe0d1c). Its quote
    /// surface is legacy's dark list row (`rgba(38, 40, 47, 1)`, `:330`); the placeholder and the quiet separator are re-derived to
    /// stay distinct from the grey page while the placeholder keeps the secondary text at 4.5:1.
    @Test func theDarkPageIsLegacysGrey() {
        let variables = Dictionary(uniqueKeysWithValues: ThemeAppearance.standard.readerVariables.map { ($0.name, $0.value) })
        #expect(variables["--app-dark-background"] == "rgb(46, 47, 51)")
        #expect(variables["--app-dark-quote-background"] == "rgb(38, 40, 47)")
        #expect(variables["--app-dark-placeholder"] == "rgb(53, 54, 59)")
        #expect(variables["--app-dark-separator"] == "rgb(74, 75, 80)")
        // The brightness slider still scales the surfaces: 0 % is black.
        var appearance = ThemeAppearance.standard
        appearance.darkBrightness = 0
        let dimmed = Dictionary(uniqueKeysWithValues: appearance.readerVariables.map { ($0.name, $0.value) })
        #expect(dimmed["--app-dark-background"] == "rgb(0, 0, 0)")
    }

    /// Acceptance criterion of #213: text, secondary text and the default night accent are at least 4.5:1 on every dark surface as
    /// the reader shows it (`readerSurfaces`), at 100 % and above. Nothing lifts the page or placeholder above 100 %
    /// (`readerSurface`): legacy's grey (#1210) has no headroom.
    @Test(arguments: [1.0, 1.25, 1.5])
    func textHasAtLeast4_5ToOneOnEveryDarkSurface(brightness: Double) {
        var appearance = ThemeAppearance.standard
        appearance.darkBrightness = brightness
        for surface in appearance.readerSurfaces where surface.variable != "--app-dark-separator" {
            let name = "\(brightness) on \(surface.variable)"
            #expect(ThemeAppearance.darkText.contrast(with: surface.color) >= 4.5, "text, \(name)")
            #expect(ThemeAppearance.darkSecondaryText.contrast(with: surface.color) >= 4.5, "secondary, \(name)")
            #expect(appearance.nightAccent.contrast(with: surface.color) >= 4.5, "accent, \(name)")
        }
    }

    /// Light: --text #1c1c1e and --secondary #6c6c70 on --background #ffffff and the quote #f2f2f7 of reader.css.
    @Test func lightTextHasAtLeast4_5ToOne() {
        for light in [ThemeColor(hex: 0xFFFFFF), ThemeColor(hex: 0xF2F2F7)] {
            #expect(ThemeColor(hex: 0x1C1C1E).contrast(with: light) >= 4.5)
            #expect(ThemeColor(hex: 0x6C6C70).contrast(with: light) >= 4.5)
        }
    }

    /// The reader's text colours are the ones `reader.css` sets, which the contrast checks use.
    @Test func theTextConstantsAreReaderCSSs() throws {
        let url = try #require(Bundle.main.url(forResource: "reader", withExtension: "css"))
        let css = try String(contentsOf: url, encoding: .utf8)
        #expect(css.contains("--text: #f2f2f7;") && css.contains("--secondary: #a1a1a6;"))
        #expect(ThemeAppearance.darkText.cssRGB == "rgb(242, 242, 247)" && ThemeAppearance.darkSecondaryText.cssRGB == "rgb(161, 161, 166)")
    }

    /// The surfaces are what the reader receives: at 150 % the page background is capped at its own value.
    @Test func theReaderSurfacesAreWhatTheReaderReceives() {
        var appearance = ThemeAppearance.standard
        appearance.darkBrightness = 1.5
        let surfaces = appearance.readerSurfaces
        let background = surfaces.first { $0.variable == "--app-dark-background" }?.color.cssRGB
        #expect(background == "rgb(46, 47, 51)", "capped: \(String(describing: background))")
        let variables = Dictionary(uniqueKeysWithValues: appearance.readerVariables.map { ($0.name, $0.value) })
        #expect(surfaces.allSatisfy { variables[$0.variable] == $0.color.cssRGB })
    }

    @Test func contrastMatchesWCAGReferenceValues() {
        #expect(abs(ThemeColor(hex: 0x000000).contrast(with: ThemeColor(hex: 0xFFFFFF)) - 21) < 1e-9)
        #expect(abs(ThemeColor(hex: 0x777777).contrast(with: ThemeColor(hex: 0xFFFFFF)) - 4.48) < 0.01)
    }

    /// A continuation message is drawn at 75 % opacity over the page (`.continuation`), its header tinted with 3 % of the accent:
    /// its date, `--secondary` text, keeps 4.5:1 on that header at every brightness (CodeRabbit on #589 measured 4.46:1 at 150 %).
    @Test(arguments: [0.0, 0.5, 1.0, 1.25, 1.5])
    func aContinuationDateKeepsItsContrastAtEveryBrightness(brightness: Double) throws {
        var appearance = ThemeAppearance.standard
        appearance.darkBrightness = brightness
        let value = try #require(appearance.readerVariables.first { $0.name == "--app-dark-background" }?.value)
        let channels = value.dropFirst(4).dropLast().split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        func mix(_ lhs: [Double], _ rhs: [Double], _ weight: Double) -> [Double] { zip(lhs, rhs).map { $0 * (1 - weight) + $1 * weight } }
        func colour(_ rgb: [Double]) -> ThemeColor { ThemeColor(red: rgb[0] / 255, green: rgb[1] / 255, blue: rgb[2] / 255) }
        let accent = [appearance.nightAccent.red, appearance.nightAccent.green, appearance.nightAccent.blue].map { $0 * 255 }
        let header = mix(channels, accent, 0.03)
        // Opacity 0.75 blends the header and the text toward the page behind them. The date is the page text colour in dark since
        // #1210 (`.message.continuation .date`): secondary text at 75 % measured 3.45:1 on the legacy grey.
        let shownHeader = mix(channels, header, 0.75)
        let shownText = mix(channels, [242, 242, 247], 0.75)
        #expect(colour(shownText).contrast(with: colour(shownHeader)) >= 4.5, "\(brightness): \(channels)")
    }

    /// The secondary text keeps 4.5:1 on the quote surface (`--placeholder`) at every brightness. The alternating message tint
    /// (#568, #577) is gone (#1210), so there is no alternate surface to check any more.
    @Test(arguments: [0.0, 0.5, 1.0, 1.5])
    func secondaryTextHoldsOnTheQuoteSurface(brightness: Double) throws {
        var appearance = ThemeAppearance.standard
        appearance.darkBrightness = brightness
        func channels(_ name: String) throws -> [Double] {
            let value = try #require(appearance.readerVariables.first { $0.name == name }?.value)
            return value.dropFirst(4).dropLast().split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        }
        func colour(_ rgb: [Double]) -> ThemeColor { ThemeColor(red: rgb[0] / 255, green: rgb[1] / 255, blue: rgb[2] / 255) }
        let placeholder = try channels("--app-dark-placeholder")
        #expect(ThemeAppearance.darkSecondaryText.contrast(with: colour(placeholder)) >= 4.5, "\(brightness): quote surface")
        // The folded quote's header is secondary text on 3 % of the text colour over the page (`--blocked-tint` in dark, `reader.css`):
        // 5 % measured 4.4999:1 on the legacy grey.
        let page = try channels("--app-dark-background")
        let folded = zip(page, [242.0, 242, 247]).map { $0 * 0.97 + $1 * 0.03 }
        #expect(ThemeAppearance.darkSecondaryText.contrast(with: colour(folded)) >= 4.5, "\(brightness): folded quote")
        // The classic header is 15 % accent over the page; its date is the page text colour in dark (`.style-classic .message .date`):
        // secondary text measured 3.75:1 there on the legacy grey, the text colour is 8.6:1.
        let accent = [appearance.nightAccent.red, appearance.nightAccent.green, appearance.nightAccent.blue].map { $0 * 255 }
        let header = zip(page, accent).map { $0 * 0.85 + $1 * 0.15 }
        #expect(ThemeAppearance.darkText.contrast(with: colour(header)) >= 4.5, "\(brightness): classic header date")
    }
}
