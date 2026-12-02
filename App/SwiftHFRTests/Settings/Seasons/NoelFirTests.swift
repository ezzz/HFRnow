import CoreGraphics
import Foundation
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// Noël soft's snowy fir and its red gift (#1616, #1625, THEMES.md §2, §4 rules 7 and 9): small, standing on the snow pile left of
/// the reply button, the same place on every screen, and readable on a light and a dark screen.
struct NoelFirTests {
    private static let line = NoelFirLayout.defaultLineHeight
    /// An iPhone 18 Pro window, in portrait and in landscape, and a phone with no home indicator (no pile).
    private static let portrait = (size: CGSize(width: 402, height: 874), inset: CGFloat(34))
    private static let landscape = (size: CGSize(width: 874, height: 402), inset: CGFloat(21))
    private static let noIndicator = (size: CGSize(width: 375, height: 667), inset: CGFloat(0))

    private func layout(
        _ window: (size: CGSize, inset: CGFloat) = portrait, lineHeight: CGFloat = line
    ) throws -> NoelFirLayout {
        try #require(NoelFirLayout(window: window.size, bottomInset: window.inset, lineHeight: lineHeight))
    }

    @Test(arguments: [20.3, 23.6, 28.4, 34.0])
    func theFirIsAtMostFourLinesAndTheGiftUnderOne(lineHeight: Double) throws {
        let result = try layout(lineHeight: lineHeight)
        #expect(result.fir.height <= 4 * lineHeight)
        #expect(abs(result.fir.height - min(3 * lineHeight, NoelFirLayout.maxFirHeight)) < 0.001)
        #expect(result.gift.height < lineHeight)
        #expect(result.gift.height <= result.fir.height / 3)
    }

    /// #1625: the fir stands on the right-hand drift of the pile, inside it from its leading end, its foot sunk in the snow, and the
    /// gift at its foot.
    @Test(arguments: [portrait, landscape])
    func theFirStandsOnTheSnowPile(window: (size: CGSize, inset: CGFloat)) throws {
        let result = try layout(window)
        let pile = try #require(
            SnowPileLayout.bottomFrames(width: window.size.width, height: window.size.height, bottomInset: window.inset).last
        )
        #expect(result.fir.minX >= pile.minX)
        #expect(result.fir.maxX <= pile.maxX)
        #expect(result.fir.maxY > pile.minY && result.fir.maxY <= pile.maxY)
        #expect(result.gift.maxY == result.fir.maxY)
        #expect(result.fir.maxY <= window.size.height)
    }

    /// #1625: the fir never passes 72 pt, so the largest text size does not lift it over the last lines of a message, and it stays
    /// inside the window.
    @Test(arguments: [portrait, landscape, noIndicator], [20.3, 28.4, 34.0, 60.0])
    func theFirIsCappedInPointsAndStaysInTheWindow(window: (size: CGSize, inset: CGFloat), lineHeight: Double) throws {
        let result = try layout(window, lineHeight: lineHeight)
        #expect(result.fir.height <= NoelFirLayout.maxFirHeight)
        #expect(result.bounds.minX >= 0 && result.bounds.maxX <= window.size.width)
        #expect(result.bounds.minY >= window.size.height - window.inset - 100)
    }

    /// Without a home indicator no pile is drawn: the fir stands on the window's bottom edge, still left of the buttons.
    @Test func withoutAPileTheFirStandsOnTheBottomEdge() throws {
        let result = try layout(Self.noIndicator)
        #expect(result.fir.maxY == Self.noIndicator.size.height)
        #expect(abs(Self.noIndicator.size.width - NoelFirLayout.composerClearance - result.fir.maxX) < 0.001)
    }

    /// #1625: the place depends on the window and its inset alone: no band, keyboard or scroll state enters it, so it is the same
    /// on every screen; and it exists for every real window, a short one (landscape, a narrow column) included: the former layout
    /// asked a band between the bars for four times its height and returned nil in a landscape band of about 200 pt.
    @Test(arguments: [CGSize(width: 874, height: 402), CGSize(width: 360, height: 300), CGSize(width: 320, height: 200),
                      CGSize(width: 402, height: 874), CGSize(width: 1024, height: 1366)])
    func theFirIsNeverAbsentFromARealWindow(size: CGSize) throws {
        for inset in [CGFloat(0), 21, 34] {
            let first = try #require(NoelFirLayout(window: size, bottomInset: inset, lineHeight: Self.line))
            #expect(first == NoelFirLayout(window: size, bottomInset: inset, lineHeight: Self.line))
            #expect(first.bounds.minY >= 0 && first.bounds.maxY <= size.height)
        }
    }

    private static func source(_ path: String) throws -> String {
        try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appending(path: "SwiftHFR/\(path)"),
            encoding: .utf8
        )
    }

    /// #1625 (operator, 2026-12-02): the fir is under the bars. The system's bars are drawn by UIKit over a screen's own content, so
    /// the fir is laid in each screen's content (`appScreenBackground()`), never in the app-root overlay that is over the bars. A
    /// pixel test is not feasible: the bars are the navigation and tab controllers' own, which a unit test host does not build the way
    /// the app does (checked on the simulator instead, #1630).
    @Test func theFirIsInEachScreenAndNotInTheOverlayOverTheBars() throws {
        let overlay = try Self.source("Settings/Seasons/SeasonalDecorations.swift")
        #expect(!overlay.contains("NoelFirScreenLayer") && !overlay.contains("NoelFirLayer"))
        let screens = try Self.source("Settings/ThemeSettingsModel.swift")
        #expect(screens.contains("NoelFirScreenLayer()") && screens.contains("overlayPreferenceValue(NoelFirHiddenKey.self)"))
    }

    /// #1625 (operator, 2026-12-02, THEMES.md §4 rule 5): the fir hides while a composer is open on the reader, and for no other
    /// reason: it is tied to the reader's composer state, with no keyboard notification, flag or scene watch of its own.
    @Test func theFirHidesOnlyWhileAComposerIsOpen() throws {
        let reader = try Self.source("Reader/TopicReaderView.swift")
        #expect(reader.contains("preference(key: NoelFirHiddenKey.self, value: model.suspendsPageInteractions)"))
        let source = try Self.source("Settings/Seasons/NoelFir.swift")
        let layer = try #require(
            source.components(separatedBy: "struct NoelFirScreenLayer").last?.components(separatedBy: "struct NoelWindowMetrics").first
        )
        for forbidden in ["keyboard", "scenescreenwatch", "noelband"] {
            #expect(!layer.lowercased().contains(forbidden), "\(forbidden)")
        }
        // The hidden preference is true while a composer is open, and combines with `||`.
        var value = false
        NoelFirHiddenKey.reduce(value: &value, nextValue: { true })
        #expect(value)
        NoelFirHiddenKey.reduce(value: &value, nextValue: { false })
        #expect(value)
        #expect(!NoelFirHiddenKey.defaultValue)
    }

    @Test func noFirForASizeThatIsNone() {
        #expect(NoelFirLayout(window: .zero, bottomInset: 0, lineHeight: Self.line) == nil)
        #expect(NoelFirLayout(window: Self.portrait.size, bottomInset: 0, lineHeight: 0) == nil)
        #expect(NoelFirLayout(window: Self.portrait.size, bottomInset: 0, lineHeight: .nan) == nil)
        #expect(NoelFirLayout(window: CGSize(width: CGFloat.infinity, height: 800), bottomInset: 0, lineHeight: Self.line) == nil)
        #expect(NoelFirLayout(window: Self.portrait.size, bottomInset: -1, lineHeight: Self.line) == nil)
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
