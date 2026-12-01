import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1606: the regular-width App Store screenshots (the iPhone Duo's inner screen and the iPad), rendered from the app's own
/// `RootLayout` over fake data, theme « Swift », dark. Skipped unless `APPSTORE_SHOT_DIR` is set, like `AppStoreShotTests`.
/// A failed wait stops the test before the shot, so a failed run never writes a PNG.
@MainActor
@Suite(.serialized, .enabled(if: AppStoreRig.folder != nil))
struct AppStoreRegularShotTests {
    /// iphone-03: the topic list and the reader side by side on the Duo's inner screen, landscape (operator, #1606).
    @Test func iphone03DuoInnerScreen() async throws {
        let rig = try AppStoreRig(initial: .tab(.favorites))
        let window = try rig.window(.duoInner)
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
        let window = try rig.window(.pad)
        defer { window.isHidden = true }
        _ = try await rig.waitForRows(8, in: window)
        let topic = AppStoreFixtures.summary(0)
        rig.root.favorites.selectedTopic = topic
        try await rig.waitForReader(rig.root.favorites.reader(for: topic), in: window)
        try AppStoreRig.shoot(window, name: "ipad-01", scale: 2)
    }

    /// ipad-02: Catégories › Hardware (the topic list in the content column) and the pizza topic open in the detail column.
    @Test func ipad02CategoriesAndTopics() async throws {
        let rig = try AppStoreRig(initial: .tab(.categories))
        let window = try rig.window(.pad)
        defer { window.isHidden = true }
        _ = try await rig.waitForRows(8, in: window)
        rig.root.categories.selectedSource = .forum(.forum(1), title: "Hardware")
        try await rig.waitForLabel(containing: "TALMMQSAR", in: window)
        let topic = AppStoreFixtures.summary(1)
        rig.root.categories.selectedTopic = topic
        try await rig.waitForReader(rig.root.categories.reader(for: topic), in: window)
        try AppStoreRig.shoot(window, name: "ipad-02", scale: 2)
    }

    /// ipad-03: Réglages › Expérimental.
    @Test func ipad03Experimental() async throws {
        let rig = try AppStoreRig(initial: .plus(.settings))
        let window = try rig.window(.pad)
        defer { window.isHidden = true }
        try await rig.tapRow("Expérimental", in: window)
        try await rig.waitForTitle("Expérimental", in: window)
        try AppStoreRig.shoot(window, name: "ipad-03", scale: 2)
    }
}
