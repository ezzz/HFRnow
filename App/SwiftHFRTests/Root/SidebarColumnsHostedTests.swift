import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1631: on the iPhone Duo's inner screen in landscape (951 × 669 pt: 2007 × 2853 px at 3x, the simulator's device profile) the
/// sidebar opens beside the list, as legacy's does, not over it. UIKit tiles the three columns there only with legacy's column
/// widths (sidebar 180-220-280, list 300-380-480, `MainWindow.swift:1859, 1903` @ 87fe0d1c); with the system's defaults (280 and
/// 340) it overlays the sidebar on the list, `.balanced` or not.
@MainActor
extension DuoLayoutHostedTests {
    func unfoldInLandscape(_ window: UIWindow, host: UIViewController) {
        window.frame = CGRect(x: 0, y: 0, width: 951, height: 669)
        host.traitOverrides.horizontalSizeClass = .regular
        host.traitOverrides.verticalSizeClass = .regular
    }

    /// The splits on screen, whatever their style (the Plus entries without a list have two columns).
    func splits(in window: UIWindow) -> [UISplitViewController] {
        controllers(in: window).compactMap { $0 as? UISplitViewController }.filter { !$0.isCollapsed }
    }

    /// The widths the split hands UIKit, on any idiom: the CI's iPhone simulator hosts the window on the cover screen's scene,
    /// where UIKit overlays the columns whatever their widths, so the tiling itself is held by the iPad test below. The sidebar is
    /// shown (saved so: two columns is the default since #2036), or its column would not have given UIKit its widths.
    @Test(arguments: [SidebarDestination.tab(.favorites), .plus(.credits)])
    func theSidebarAndTheListTakeLegacysWidths(destination: SidebarDestination) async throws {
        let store = InMemorySettingsStore()
        store.set("all", for: SettingKey.splitColumnVisibility)
        let hosted = try host(initial: destination, store: store)
        defer { hosted.window.isHidden = true }
        let window = hosted.window
        unfoldInLandscape(window, host: hosted.host)
        let shown = await settle(window) { splits(in: window).contains { $0.displayMode != .secondaryOnly } }
        let split = try #require(splits(in: window).first, "no split: tab bar \(hasTabBar(window))")
        #expect(shown, "display mode \(split.displayMode.rawValue)")
        #expect(split.minimumPrimaryColumnWidth == 180)
        #expect(split.preferredPrimaryColumnWidth == 220)
        #expect(split.maximumPrimaryColumnWidth == 280)
        guard split.style == .tripleColumn else { return }
        #expect(split.minimumSupplementaryColumnWidth == 300)
        #expect(split.preferredSupplementaryColumnWidth == 380)
        #expect(split.maximumSupplementaryColumnWidth == 480)
    }

    /// At the Duo's inner landscape size, the sidebar shown (saved so, #2036, and again after a hide and a show as the toolbar button
    /// does) tiles beside the list and the topic: UIKit's `twoBesideSecondary`, not `twoOverSecondary` over the list. Measured on
    /// the iPad idiom: the phone-idiom simulator cannot unfold (its scene is the cover screen's, LOT-147).
    @Test(.enabled { await TestDevice.isPad })
    func theSidebarOpensBesideTheListOnTheInnerScreenInLandscape() async throws {
        let store = InMemorySettingsStore()
        store.set("all", for: SettingKey.splitColumnVisibility)
        let hosted = try host(store: store)
        defer { hosted.window.isHidden = true }
        let window = hosted.window
        unfoldInLandscape(window, host: hosted.host)
        let tiled = { split(in: window).map { $0.displayMode == .twoBesideSecondary && $0.splitBehavior == .tile } ?? false }
        let atLaunch = await settle(window) { tiled() }
        let mode = {
            let shown = split(in: window)
            return "mode \(String(describing: shown?.displayMode.rawValue)), behavior \(String(describing: shown?.splitBehavior.rawValue))"
        }
        #expect(atLaunch, "at launch: \(mode())")

        let columns = try #require(split(in: window))
        columns.hide(.primary)
        #expect(await settle(window) { columns.displayMode == .oneBesideSecondary }, "hidden: \(mode())")
        #expect(await settle(window) { store.value(for: SettingKey.splitColumnVisibility) == "doubleColumn" }, "the choice was not saved")
        columns.show(.primary)
        #expect(await settle(window) { tiled() }, "shown again: \(mode())")
    }
}
