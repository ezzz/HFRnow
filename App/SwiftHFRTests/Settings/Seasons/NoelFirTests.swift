import CoreGraphics
import Foundation
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// Noël soft's snowy fir and its red gift (#1616, THEMES.md §2, §4 rules 7 and 9): small, flush with the trailing edge, clear of
/// the bars and of every control in them, and readable on a light and a dark screen.
struct NoelFirTests {
    private static let line = NoelFirLayout.defaultLineHeight
    /// An iPhone 18 Pro window and what the band leaves of it (`NoelBand`: the overlay stands in the safe area).
    private static let window = CGSize(width: 402, height: 874)
    private static let safeTop: CGFloat = 62
    private static let safeBottom: CGFloat = 34

    private static var band: CGSize {
        CGSize(
            width: window.width,
            height: window.height - safeTop - safeBottom - NoelBand<EmptyView>.topBand - NoelBand<EmptyView>.bottomBand
        )
    }

    private func layout(area: CGSize = band, lineHeight: CGFloat = line) throws -> NoelFirLayout {
        try #require(NoelFirLayout(area: area, lineHeight: lineHeight))
    }

    @Test(arguments: [20.3, 23.6, 28.4, 34.0])
    func theFirIsAtMostFourLinesAndTheGiftUnderOne(lineHeight: Double) throws {
        let result = try layout(lineHeight: lineHeight)
        #expect(result.fir.height <= 4 * lineHeight)
        #expect(result.fir.height >= 3 * lineHeight)
        #expect(result.gift.height < lineHeight)
        #expect(result.gift.height < result.fir.height / 3)
    }

    @Test func theFirStandsAlmostFlushWithTheTrailingEdgeOnTheBandsBottom() throws {
        let result = try layout()
        #expect(abs(Self.band.width - result.fir.maxX - NoelFirLayout.trailingInset) < 0.001)
        #expect(result.fir.maxX <= Self.band.width)
        #expect(abs(result.fir.maxY - Self.band.height) < 0.001)
        #expect(abs(result.gift.maxY - Self.band.height) < 0.001)
    }

    /// The gift stands at the fir's foot, left of the trunk, inside the fir's width, and does not cover the trunk.
    @Test(arguments: [20.3, 28.4, 34.0])
    func theGiftStandsAtTheFirsFootLeftOfTheTrunk(lineHeight: Double) throws {
        let result = try layout(lineHeight: lineHeight)
        let trunkLeft = result.fir.minX + NoelFirLayout.trunk.minX * result.fir.width
        #expect(result.gift.minX >= result.fir.minX)
        #expect(result.gift.maxX <= trunkLeft)
        #expect(result.fir.contains(CGPoint(x: result.gift.midX, y: result.gift.midY)))
        #expect(result.bounds == result.fir.union(result.gift))
    }

    /// Rule 9: in the window's coordinates, below the navigation bar's band and above the bottom band that holds the tab bar, the
    /// toolbar with the reader's « + » and the composer's controls, and the home indicator under it.
    @Test func theFirStaysBetweenTheBarsOfTheWindow() throws {
        let result = try layout()
        let top = Self.safeTop + NoelBand<EmptyView>.topBand
        let bottomLimit = Self.window.height - Self.safeBottom - NoelBand<EmptyView>.bottomBand
        let inWindow = result.bounds.offsetBy(dx: 0, dy: top)
        #expect(inWindow.minY >= top)
        #expect(inWindow.maxY <= bottomLimit + 0.001)
        #expect(inWindow.maxX <= Self.window.width)
        // The bottom band is at least what the tab bar and the toolbar need (the reader's « + » sits in it).
        #expect(NoelBand<EmptyView>.bottomBand >= 64)
    }

    /// The bars and controls of the window, as frames: the navigation bar, the tab bar and the reader's « + » in the bottom bar.
    @Test(arguments: [20.3, 34.0])
    func theFirTouchesNoBarNorTheReplyButton(lineHeight: Double) throws {
        let result = try layout(lineHeight: lineHeight)
        let inWindow = result.bounds.offsetBy(dx: 0, dy: Self.safeTop + NoelBand<EmptyView>.topBand)
        let navigationBar = CGRect(x: 0, y: 0, width: Self.window.width, height: Self.safeTop + 96)
        let bottomBar = CGRect(x: 0, y: Self.window.height - Self.safeBottom - 62, width: Self.window.width, height: 62 + Self.safeBottom)
        let replyButton = CGRect(x: Self.window.width - 16 - 44, y: bottomBar.minY + 9, width: 44, height: 44)
        for frame in [navigationBar, bottomBar, replyButton] { #expect(!inWindow.intersects(frame)) }
    }

    @Test func noFirInABandTooSmallForIt() throws {
        let height = Self.line * NoelFirLayout.firLines
        #expect(NoelFirLayout(area: CGSize(width: 400, height: height * 3.9), lineHeight: Self.line) == nil)
        #expect(NoelFirLayout(area: CGSize(width: height * 0.72 * 3.9, height: 600), lineHeight: Self.line) == nil)
        #expect(NoelFirLayout(area: CGSize(width: 400, height: height * 4), lineHeight: Self.line) != nil)
        #expect(NoelFirLayout(area: .zero, lineHeight: Self.line) == nil)
        #expect(NoelFirLayout(area: Self.band, lineHeight: 0) == nil)
        #expect(NoelFirLayout(area: Self.band, lineHeight: .nan) == nil)
    }

    /// The tiers are in the unit square, narrower going up, and each snow cap lies inside its own tier's triangle.
    @Test func theTiersAndTheirSnowStayInsideTheUnitSquareAndTheirTriangle() {
        let tiers = NoelFirLayout.tiers
        #expect(tiers.count == 3)
        #expect(tiers.map(\.halfWidth) == tiers.map(\.halfWidth).sorted())
        for tier in tiers {
            #expect(tier.apexY >= 0 && tier.baseY <= 1 && tier.halfWidth <= 0.5)
            for point in tier.snow {
                #expect(point.y >= tier.apexY - 0.0001 && point.y <= tier.baseY)
                #expect(abs(point.x - 0.5) <= tier.halfWidth(at: point.y) + 0.0001, "\(point)")
            }
        }
        let trunk = NoelFirLayout.trunk
        #expect(trunk.minX >= 0 && trunk.maxX <= 1 && trunk.minY >= 0 && trunk.maxY <= 1)
        #expect(trunk.maxY > (NoelFirLayout.tiers.map(\.baseY).max() ?? 1))
    }

    /// Rule 7: every flat fill reads at 3:1 on the lightest and the darkest screen, at the layer's opacity; the outline reads on
    /// the light one (on the dark one the fills carry the shape).
    @Test func theColoursKeepTheirContrastOnLightAndDarkScreens() {
        for fill in [NoelFirPalette.needles, NoelFirPalette.trunk, NoelFirPalette.snow] {
            #expect(Self.contrast(fill, over: 0) >= 3)
        }
        for fill in [NoelFirPalette.needles, NoelFirPalette.trunk] {
            #expect(Self.contrast(fill, over: 1) >= 3)
        }
        #expect(Self.contrast(NoelFirPalette.outline, over: 1) >= 3)
        #expect(NoelFirPalette.opacity > 0 && NoelFirPalette.opacity < 1)
    }

    @Test func theGiftImageIsTheNoelGiftArt() throws {
        let image = try #require(UIImage(named: "NoelGift"))
        #expect(abs(image.size.width / image.size.height - NoelFirLayout.giftAspectRatio) < 0.01)
    }

    /// WCAG contrast ratio of `colour`, drawn at the layer's opacity over a grey screen (0 black, 1 white).
    private static func contrast(_ colour: NoelFirPalette.RGB, over screen: Double) -> Double {
        func channel(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        func luminance(_ rgb: NoelFirPalette.RGB) -> Double {
            0.2126 * channel(rgb.red) + 0.7152 * channel(rgb.green) + 0.0722 * channel(rgb.blue)
        }
        let alpha = NoelFirPalette.opacity
        let blended = NoelFirPalette.RGB(
            red: alpha * colour.red + (1 - alpha) * screen, green: alpha * colour.green + (1 - alpha) * screen,
            blue: alpha * colour.blue + (1 - alpha) * screen
        )
        let backdrop = luminance(NoelFirPalette.RGB(red: screen, green: screen, blue: screen))
        let lighter = max(luminance(blended), backdrop)
        let darker = min(luminance(blended), backdrop)
        return (lighter + 0.05) / (darker + 0.05)
    }
}

/// « Sapin et cadeau » (#1616): the switch is on by default, stored per device, and decides on the fir alone, whatever the
/// animations setting and Reduce Motion say (the fir is static art, THEMES.md §4 rule 1).
@MainActor
struct NoelFirSwitchTests {
    @Test func theFirIsOnByDefaultInNoelSoftAndStoredWhenSwitchedOff() {
        let clock = SeasonTestClock(1, 12, 2026)
        let store = InMemorySettingsStore()
        let model = clock.model(store: store)
        model.sceneDidBecomeActive()
        #expect(model.activeTheme == .noelSoft)
        #expect(model.firEnabled && model.showsFir)
        model.firEnabled = false
        #expect(!model.showsFir)
        #expect(!store.value(for: SettingKey.seasonalFir))
        // A relaunch finds it off; the other switches are untouched.
        let later = clock.model(store: store)
        #expect(!later.firEnabled && !later.showsFir)
        #expect(later.animationsEnabled)
        later.firEnabled = true
        #expect(store.value(for: SettingKey.seasonalFir) && later.showsFir)
    }

    @Test func theFirIgnoresTheAnimationSettingButNotTheTheme() {
        let clock = SeasonTestClock(1, 12, 2026)
        let model = clock.model(store: InMemorySettingsStore())
        model.sceneDidBecomeActive()
        model.animationsEnabled = false
        #expect(!model.snowFalls)
        #expect(model.showsFir)
        model.select(.noelAbuse)
        #expect(!model.showsFir)
    }
}
