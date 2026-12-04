import CoreGraphics
import Foundation
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The fir is drawn once, by the root, and hidden while any composer is open (#1625, #1630; THEMES.md §4 rule 5).
struct NoelFirComposerTests {
    private static func source(_ path: String) throws -> String {
        try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appending(path: "SwiftHFR/\(path)"),
            encoding: .utf8
        )
    }

    /// #1625 (operator, 2026-12-02): one fir for the window, drawn by the app-root overlay, not by a screen: no screen root, composer
    /// or reader draws or hides it, so nothing duplicates. #1652: the lists and the reader only report where they put it.
    @Test func theFirIsDrawnOnceByTheRootOverlayAndByNoScreen() throws {
        let root = try Self.source("Settings/Seasons/SeasonalDecorations.swift")
        #expect(root.components(separatedBy: "NoelFirLayer()").count - 1 == 1)
        #expect(root.contains("model.showsFir && !model.hasOpenComposer"))
        for screen in ["Settings/ThemeSettingsModel.swift", "Reader/TopicReaderView.swift", "Composer/ReplyComposerView.swift",
                       "Root/RootTabsView.swift", "Root/RootSidebarView.swift", "Messages/MessagesRootView.swift"] {
            let text = try Self.source(screen)
            #expect(!text.contains("NoelFir"), "\(screen)")
        }
        #expect(try Self.source("Common/ListLook.swift").contains(".noelFirScreen(.list)"))
        #expect(try Self.source("Reader/TopicReaderView.swift").contains(".noelFirScreen(pageButtons.placement.noelFirRole)"))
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
