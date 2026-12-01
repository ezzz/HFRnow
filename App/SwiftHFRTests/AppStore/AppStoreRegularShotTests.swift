import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1606: the regular-width App Store screenshots (the iPhone Duo's inner screen and the iPad), rendered from the real
/// `RootSidebarView` over fake data, theme « Swift », dark. Skipped unless `APPSTORE_SHOT_DIR` is set, like `AppStoreShotTests`.
/// The simulator is an iPhone: the window gets the regular size classes an iPad or an unfolded Duo has by trait override.
@MainActor
@Suite(.serialized, .enabled(if: AppStoreRig.folder != nil))
struct AppStoreRegularShotTests {
    /// The inner screen in landscape, as `ReaderCoverRailHostedTests.shape` sizes it (890 x 626): list and reader are tiled there.
    private let duo = CGSize(width: 890, height: 626)
    private let pad = CGSize(width: 820, height: 1180)

    private func root(_ rig: AppStoreRig) -> RootSidebarView {
        RootSidebarView(model: rig.root, environment: rig.environment)
    }

    /// iphone-03: the topic list and the reader side by side, as on the Duo's inner screen.
    @Test func iphone03DuoInnerScreen() async throws {
        let rig = try AppStoreRig(initial: .tab(.favorites))
        let window = try rig.window(root(rig), size: duo, regular: true)
        defer { window.isHidden = true }
        _ = try await rig.waitForRows(3, in: window)
        let topic = AppStoreFixtures.summary(1)
        rig.root.favorites.selectedTopic = topic
        try await rig.waitForReader(rig.root.favorites.reader(for: topic), in: window)
        try await Task.sleep(for: .seconds(1))
        try AppStoreRig.shoot(window, name: "iphone-03", scale: 3)
    }

    /// ipad-01: Favoris and the reader.
    @Test func ipad01FavoritesAndReader() async throws {
        let rig = try AppStoreRig(initial: .tab(.favorites))
        let window = try rig.window(root(rig), size: pad, regular: true)
        defer { window.isHidden = true }
        _ = try await rig.waitForRows(8, in: window)
        let topic = AppStoreFixtures.summary(0)
        rig.root.favorites.selectedTopic = topic
        try await rig.waitForReader(rig.root.favorites.reader(for: topic), in: window)
        try AppStoreRig.shoot(window, name: "ipad-01", scale: 2)
    }

    /// ipad-02: Catégories › Hardware (the topic list in the content column) and a topic open in the detail column.
    @Test func ipad02CategoriesAndTopics() async throws {
        let rig = try AppStoreRig(initial: .tab(.categories))
        let window = try rig.window(root(rig), size: pad, regular: true)
        defer { window.isHidden = true }
        _ = try await rig.waitForRows(8, in: window)
        rig.root.categories.selectedSource = .forum(.forum(1), title: "Hardware")
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let shown = await AppStoreRig.wait(window) {
            HostedAccessibility.elements(under: window).contains { $0.accessibilityLabel?.contains("TALMMQSAR") == true }
        }
        #expect(shown, "the topic list is not on screen")
        let topic = AppStoreFixtures.summary(0)
        rig.root.categories.selectedTopic = topic
        try await rig.waitForReader(rig.root.categories.reader(for: topic), in: window)
        try AppStoreRig.shoot(window, name: "ipad-02", scale: 2)
    }

    /// ipad-03: Réglages › Expérimental.
    @Test func ipad03Experimental() async throws {
        let rig = try AppStoreRig(initial: .plus(.settings))
        let window = try rig.window(root(rig), size: pad, regular: true)
        defer { window.isHidden = true }
        try await rig.tapRow("Expérimental", in: window)
        await rig.waitForTitle("Expérimental", in: window)
        try AppStoreRig.shoot(window, name: "ipad-03", scale: 2)
    }
}
