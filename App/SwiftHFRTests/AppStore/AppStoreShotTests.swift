import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// #1606: the iPhone App Store screenshots, rendered from the real root of the app over fake data, theme « Swift », dark.
/// Skipped unless `APPSTORE_SHOT_DIR` names a folder (`TEST_RUNNER_APPSTORE_SHOT_DIR` for `xcodebuild test`), so CI pays nothing.
/// The data is invented (`userN` pseudos); see `AppStoreFixtures`.
@MainActor
@Suite(.serialized, .enabled(if: AppStoreRig.folder != nil))
struct AppStoreShotTests {
    private let phone = CGSize(width: 402, height: 874)

    /// iphone-01: Catégories.
    @Test func iphone01Categories() async throws {
        let rig = try AppStoreRig(initial: .tab(.categories))
        let window = try rig.window(RootTabsView(model: rig.root, environment: rig.environment), size: phone, regular: false)
        defer { window.isHidden = true }
        _ = try await rig.waitForRows(8, in: window)
        try await Task.sleep(for: .seconds(1))
        try AppStoreRig.shoot(window, name: "iphone-01", scale: 3)
    }

    /// iphone-02: the reader on one topic, last page (1997 / 1997), opened from Favoris.
    @Test func iphone02Reader() async throws {
        let rig = try AppStoreRig(initial: .tab(.favorites))
        let window = try rig.window(RootTabsView(model: rig.root, environment: rig.environment), size: phone, regular: false)
        defer { window.isHidden = true }
        _ = try await rig.waitForRows(8, in: window)
        let topic = AppStoreFixtures.summary(0)
        rig.root.favorites.selectedTopic = topic
        try await rig.waitForReader(rig.root.favorites.reader(for: topic), in: window)
        try AppStoreRig.shoot(window, name: "iphone-02", scale: 3)
    }

    /// iphone-04: Favoris, nine topics, none selected: a compact iPhone clears the selection when the reader closes.
    @Test func iphone04Favorites() async throws {
        let rig = try AppStoreRig(initial: .tab(.favorites))
        let window = try rig.window(RootTabsView(model: rig.root, environment: rig.environment), size: phone, regular: false)
        defer { window.isHidden = true }
        _ = try await rig.waitForRows(8, in: window)
        try await Task.sleep(for: .seconds(1))
        try AppStoreRig.shoot(window, name: "iphone-04", scale: 3)
    }

    /// iphone-05: Réglages › Thème, reached as a user does: Plus, Réglages, Thème.
    @Test func iphone05Theme() async throws {
        let rig = try AppStoreRig(initial: .tab(.more))
        let window = try rig.window(RootTabsView(model: rig.root, environment: rig.environment), size: phone, regular: false)
        defer { window.isHidden = true }
        rig.root.plusEntry = .settings
        try await rig.tapRow("Thème", in: window)
        await rig.waitForTitle("Thème", in: window)
        // The gallery under the mode tiles and the seasonal themes: the list scrolls until its first row sits near the top.
        await rig.scroll(toRow: "Legacy", top: 200, in: window)
        try AppStoreRig.shoot(window, name: "iphone-05", scale: 3)
    }

    /// iphone-06: Réglages › Expérimental.
    @Test func iphone06Experimental() async throws {
        let rig = try AppStoreRig(initial: .tab(.more))
        let window = try rig.window(RootTabsView(model: rig.root, environment: rig.environment), size: phone, regular: false)
        defer { window.isHidden = true }
        rig.root.plusEntry = .settings
        try await rig.tapRow("Expérimental", in: window)
        await rig.waitForTitle("Expérimental", in: window)
        try AppStoreRig.shoot(window, name: "iphone-06", scale: 3)
    }
}
