import CoreGraphics
import Foundation
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// Noël soft's snowy fir and its red gift (#1616, #1625, THEMES.md §2, §4 rules 5, 7 and 9): small, one for the window, in the
/// strip of the snow pile below the bars, hidden while a composer is open, and readable on a light and a dark screen.
struct NoelFirTests {
    /// An iPhone 18 Pro window, in portrait and in landscape, and a phone with no home indicator (no strip below the bars).
    private static let portrait = (size: CGSize(width: 402, height: 874), inset: CGFloat(34))
    private static let landscape = (size: CGSize(width: 874, height: 402), inset: CGFloat(21))
    private static let noIndicator = (size: CGSize(width: 375, height: 667), inset: CGFloat(0))

    private func layout(_ window: (size: CGSize, inset: CGFloat) = portrait) throws -> NoelFirLayout {
        try #require(NoelFirLayout(window: window.size, bottomInset: window.inset))
    }

    /// #1625 (operator, 2026-12-02): the fir is small and stands in the strip below the bars, between their bottom edge and the
    /// window's: its top is under the bars' bottom edge, its foot on the window's bottom edge, the gift at its foot.
    @Test(arguments: [portrait, landscape])
    func theFirStandsInTheStripBelowTheBars(window: (size: CGSize, inset: CGFloat)) throws {
        let result = try layout(window)
        let barsBottom = window.size.height - NoelFirLayout.strip(bottomInset: window.inset)
        #expect(result.fir.minY > barsBottom)
        #expect(result.fir.maxY == window.size.height)
        #expect(result.gift.maxY == result.fir.maxY)
        #expect(result.bounds.minX >= 0 && result.bounds.maxX <= window.size.width)
        #expect(result.gift.height < result.fir.height / 2)
    }

    /// On the pile: inside the trailing drift, from its leading end, which is clear of the home indicator's width.
    @Test(arguments: [portrait, landscape])
    func theFirStandsOnTheTrailingDriftOfThePile(window: (size: CGSize, inset: CGFloat)) throws {
        let result = try layout(window)
        let pile = try #require(
            SnowPileLayout.bottomFrames(width: window.size.width, height: window.size.height, bottomInset: window.inset).last
        )
        #expect(result.fir.minX >= pile.minX)
        #expect(result.fir.maxX <= pile.maxX)
        #expect(result.fir.midX > window.size.width / 2 + SnowPileLayout.homeIndicatorClearance / 2)
    }

    /// Rule: a window without a home indicator has no free strip below the bars, and so no fir; the same on every screen of it.
    @Test func withoutAHomeIndicatorThereIsNoFir() {
        #expect(NoelFirLayout(window: Self.noIndicator.size, bottomInset: 0) == nil)
        #expect(NoelFirLayout(window: .zero, bottomInset: 34) == nil)
        #expect(NoelFirLayout(window: CGSize(width: CGFloat.infinity, height: 800), bottomInset: 34) == nil)
        #expect(NoelFirLayout(window: Self.portrait.size, bottomInset: -1) == nil)
        #expect(NoelFirLayout(window: Self.portrait.size, bottomInset: .nan) == nil)
    }

    /// #1625: the place depends on the window and its inset alone (the function takes nothing else: no screen, keyboard or text
    /// size), so a push, a pop, a tab or a column change re-lays nothing out: the same inputs give the same frames.
    @Test(arguments: [CGSize(width: 874, height: 402), CGSize(width: 360, height: 300), CGSize(width: 402, height: 874),
                      CGSize(width: 1024, height: 1366)])
    func theLayoutIsAFunctionOfTheWindowAndItsInsetAlone(size: CGSize) throws {
        for inset in [CGFloat(21), 34] {
            let first = try #require(NoelFirLayout(window: size, bottomInset: inset))
            #expect(first == NoelFirLayout(window: size, bottomInset: inset))
            #expect(first.bounds.minY >= size.height - inset && first.bounds.maxY <= size.height)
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

    /// #1625 (operator, 2026-12-02): one fir for the window, drawn by the app-root overlay, not by a screen: no screen root, composer
    /// or reader draws or hides it, so nothing duplicates and nothing moves with a screen change.
    @Test func theFirIsDrawnOnceByTheRootOverlayAndByNoScreen() throws {
        let root = try Self.source("Settings/Seasons/SeasonalDecorations.swift")
        #expect(root.components(separatedBy: "NoelFirLayer()").count - 1 == 1)
        #expect(root.contains("model.showsFir && !model.hasOpenComposer"))
        for screen in ["Settings/ThemeSettingsModel.swift", "Reader/TopicReaderView.swift", "Composer/ReplyComposerView.swift",
                       "Root/RootTabsView.swift", "Root/RootSidebarView.swift", "Messages/MessagesRootView.swift"] {
            let text = try Self.source(screen)
            #expect(!text.contains("NoelFir"), "\(screen)")
        }
    }

    /// #1625 (rule 5): « a composer is open » has one source, the seasonal model, fed by every composer view; the reply composer
    /// (docked, sheet, cover; reply, new topic, private message, edit) and the moderator's alert carry the mark.
    @Test func everyComposerViewMarksItselfOpen() throws {
        let reply = try Self.source("Composer/ReplyComposerView.swift")
        let alert = try Self.source("Reader/Actions/ModeratorAlertComposerView.swift")
        #expect(reply.contains(".marksComposerOpen()"))
        #expect(alert.contains(".marksComposerOpen()"))
    }

    /// The model hides the fir while any composer is open, in any window and of any kind, and shows it again once all are closed.
    @MainActor @Test func theFirHidesWhileAnyComposerIsOpen() {
        let model = SeasonalThemeModel(store: InMemorySettingsStore())
        let reader = UUID(), newTopic = UUID()
        #expect(!model.hasOpenComposer)
        model.composer(reader, isOpen: true)
        model.composer(reader, isOpen: true)
        model.composer(newTopic, isOpen: true)
        #expect(model.hasOpenComposer)
        model.composer(reader, isOpen: false)
        #expect(model.hasOpenComposer)
        model.composer(newTopic, isOpen: false)
        #expect(!model.hasOpenComposer)
        model.composer(newTopic, isOpen: false)
        #expect(!model.hasOpenComposer)
    }

    /// #1630 round 3: a window closed with its composer open takes the composer with it, so the fir is never stuck hidden, and
    /// the composers of another window still hide it.
    @MainActor @Test func aDisconnectedSceneTakesItsComposersWithIt() {
        let model = SeasonalThemeModel(store: InMemorySettingsStore())
        let first = UUID(), second = UUID(), third = UUID()
        model.composer(first, scene: { "A" }, isOpen: true)
        model.composer(second, scene: { "A" }, isOpen: true)
        model.composer(third, scene: { "B" }, isOpen: true)
        model.sceneDisconnected("A")
        #expect(model.hasOpenComposer, "the composer of scene B still hides the fir")
        model.sceneDisconnected("B")
        #expect(!model.hasOpenComposer, "every scene is gone: the fir shows again")
        // A late `onDisappear` of a composer the disconnect already cleared is harmless.
        model.composer(first, isOpen: false)
        #expect(!model.hasOpenComposer)
    }

    /// A composer recorded before its view reached a window (a sheet's content appears first) is resolved at the disconnect: it
    /// is in the scene once it is in a window, and gone with it; one still in no window goes at the next disconnect.
    @MainActor @Test func aComposerRecordedBeforeItsWindowIsClearedWithItsScene() {
        let model = SeasonalThemeModel(store: InMemorySettingsStore())
        let scene = SceneBox()
        model.composer(UUID(), scene: { scene.value }, isOpen: true)
        model.sceneDisconnected("other")
        #expect(!model.hasOpenComposer, "a composer in no window cannot be shown")
        model.composer(UUID(), scene: { scene.value }, isOpen: true)
        scene.value = "A"
        model.sceneDisconnected("B")
        #expect(model.hasOpenComposer, "its window is another scene's")
        model.sceneDisconnected("A")
        #expect(!model.hasOpenComposer)
    }

    /// #1630 round 3, hosted: the modifier every composer carries marks the model open while its view is in a window and clears it
    /// once the view is removed (not a source-text check).
    @MainActor @Test func aComposerViewMarksTheModelWhileItIsShown() async throws {
        let model = SeasonalThemeModel(store: InMemorySettingsStore())
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        window.rootViewController = UIHostingController(rootView: Color.clear.marksComposerOpen().environment(model))
        window.isHidden = false
        defer { window.isHidden = true }
        #expect(await Self.wait { model.hasOpenComposer }, "the composer was never marked open")
        window.rootViewController = UIHostingController(rootView: Color.clear)
        #expect(await Self.wait { !model.hasOpenComposer }, "the composer's mark stayed after its view went")
        // Its scene disconnects while it is shown: the mark goes with it, whenever the view reached its window (#1630 r3b).
        window.rootViewController = UIHostingController(rootView: Color.clear.marksComposerOpen().environment(model))
        #expect(await Self.wait { model.hasOpenComposer })
        model.sceneDisconnected(try #require(scene.session.persistentIdentifier as String?))
        #expect(!model.hasOpenComposer, "the composer of a disconnected scene stayed")
    }

    /// Polls `condition` for up to five seconds.
    @MainActor private static func wait(_ condition: () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(5)
        while !condition() {
            if clock.now > deadline { return false }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return true
    }

    /// #1625, round 3 (operator arbitration, 2026-12-02): the fir's frame lies entirely below the frames of the bars. Stand-ins are
    /// the frames measured on an iPhone 18 Pro (402 x 874, portrait) in the round-3 review probe: the floating tab bar's Plus tab
    /// platter at x 282-377, y 791-853, and the reader's refresh and reply pill at x 268-374, y 798-846.
    @Test func theFirLiesBelowTheFramesOfTheBars() throws {
        let plusTabPlatter = CGRect(x: 282, y: 791, width: 95, height: 62)
        let readerPill = CGRect(x: 268, y: 798, width: 106, height: 48)
        let result = try layout()
        for bar in [plusTabPlatter, readerPill] {
            #expect(result.fir.minY >= bar.maxY, "the fir starts above the bottom of a bar")
            #expect(!result.fir.intersects(bar))
            #expect(!result.gift.intersects(bar))
        }
    }

    /// #1625, on the rendered pixels: the layer is hosted in a real window with a home indicator's inset and drawn. There is no pixel
    /// of the fir where the bars are (a floating bar ends at the strip's top; a pill and a tab bar are above it), and there are some
    /// in the strip, in the trailing half and clear of the home indicator.
    @MainActor @Test func theFirIsDrawnInTheStripAndNowhereInTheBars() async throws {
        let size = Self.portrait.size
        let host = UIHostingController(rootView: ZStack { Color.white; NoelFirLayer() }.ignoresSafeArea(.container, edges: .top))
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        // #1648: a window inherits the bottom inset only where it overlaps the screen's own: a 402 x 874 window on a taller screen
        // (the iPhone 18 Pro Max of the Mac CI, 956 pt) has none. The host is given the iPhone 18 Pro's inset whatever the screen.
        host.additionalSafeAreaInsets.bottom = max(0, Self.portrait.inset - window.safeAreaInsets.bottom)
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        let image = UIGraphicsImageRenderer(size: size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        try #require(host.view.safeAreaInsets.bottom == Self.portrait.inset)
        let stripTop = size.height - NoelFirLayout.strip(bottomInset: host.view.safeAreaInsets.bottom)
        // The bars: the floating tab bar or the reader's pill, as one frame from well above the strip down to its top.
        let bars = CGRect(x: 0, y: stripTop - 90, width: size.width, height: 90)
        let strip = CGRect(x: 0, y: stripTop, width: size.width, height: size.height - stripTop)
        #expect(Self.inkedPixels(of: image, in: bars) == 0, "fir pixels in the bars")
        #expect(Self.inkedPixels(of: image, in: strip) > 20, "no fir pixel in the strip")
        let leading = CGRect(x: 0, y: stripTop, width: size.width / 2, height: strip.height)
        #expect(Self.inkedPixels(of: image, in: leading) == 0, "fir pixels in the leading half of the strip")
    }

    /// Pixels of `rect` that are not the white of the stand-in screen.
    private static func inkedPixels(of image: UIImage, in rect: CGRect) -> Int {
        guard let cgImage = image.cgImage else { return 0 }
        let scale = image.scale
        let crop = CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
        guard let part = cgImage.cropping(to: crop) else { return 0 }
        let width = part.width, height = part.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return 0 }
        context.draw(part, in: CGRect(x: 0, y: 0, width: width, height: height))
        return stride(from: 0, to: data.count, by: 4).filter { data[$0] < 235 || data[$0 + 1] < 235 || data[$0 + 2] < 235 }.count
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

    /// #1617 (operator, 2026-12-02): Noël abusé has the fir and gift too, in addition to its backdrop's tree, under the same switch;
    /// a theme of another family, or none, has none.
    @Test func theFirIgnoresTheAnimationSettingButNotTheTheme() {
        let clock = SeasonTestClock(1, 12, 2026)
        let model = clock.model(store: InMemorySettingsStore())
        model.sceneDidBecomeActive()
        model.animationsEnabled = false
        #expect(!model.snowFalls)
        #expect(model.showsFir)
        model.select(.noelAbuse)
        #expect(model.showsFir)
        model.firEnabled = false
        #expect(!model.showsFir)
        model.firEnabled = true
        model.select(nil)
        #expect(!model.showsFir)
    }
}

/// The scene a test composer reports, changed after it is recorded (a reference, as the app's `WindowReference` is).
@MainActor private final class SceneBox {
    var value: String?
}
