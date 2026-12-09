import SwiftUI
import UIKit

/// What a seasonal overlay of one scene needs to know about its screen: the scene's id, its window and the keyboard. One per layer
/// (`@State`); every overlay asks `state` whether the screen is clear (THEMES.md §4 rule 5). Written once for the Noël packing,
/// the crossings, the Fête nationale and the arrival alert (#1542), so the next season is a layout and an art file.
@MainActor
final class SceneScreen {
    /// This scene, for the models' « one scene plays it » rules.
    let id = UUID()
    /// The window the layer is in, read without keeping it alive.
    let window = WindowReference()
    /// The keyboard is up (kept by `sceneScreenWatch`).
    fileprivate(set) var isKeyboardVisible = false
    /// Whether the app lock covers the screen; set by `sceneScreenWatch` from its owner's closure.
    fileprivate var isCovered: @MainActor () -> Bool = { false }

    /// The screen as it is now.
    var state: SeasonalThemeModel.ScreenState {
        SeasonalThemeModel.ScreenState(isCovered: isCovered(), isPresenting: window.isPresenting, isKeyboardVisible: isKeyboardVisible)
    }
}

/// Keeps a `SceneScreen` up to date: reads the window, follows the keyboard, reports the scene's phase, and releases the scene
/// when the view goes. The keyboard is read at `keyboardWillShow` by every overlay (the arrival alert listened to `keyboardDidShow`
/// before #1542: an overlay never wants to start under a rising keyboard).
struct SceneScreenWatch: ViewModifier {
    let screen: SceneScreen
    /// The keyboard comes up: the overlay stops what it plays.
    let onKeyboardShow: @MainActor () -> Void
    /// The keyboard went away (the overlay may show again).
    let onKeyboardHide: @MainActor () -> Void
    /// This scene became active (`true`) or left.
    let onPhase: @MainActor (_ active: Bool) -> Void
    /// The view goes away.
    let onRelease: @MainActor () -> Void
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .background(WindowReader(reference: screen.window))
            .task {
                for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardWillShowNotification) {
                    screen.isKeyboardVisible = true
                    onKeyboardShow()
                }
            }
            .task {
                for await _ in NotificationCenter.default.notifications(named: UIResponder.keyboardDidHideNotification) {
                    screen.isKeyboardVisible = false
                    onKeyboardHide()
                }
            }
            // Each scene reports its own phase: only an active scene plays, and another window leaving never ends it.
            .onChange(of: scenePhase, initial: true) { _, phase in onPhase(phase == .active) }
            .onDisappear { onRelease() }
    }
}

extension View {
    /// Follows `screen` (window, keyboard, phase); `isCovered` tells whether the app lock covers it.
    func sceneScreenWatch(
        _ screen: SceneScreen, isCovered: @escaping @MainActor () -> Bool,
        onKeyboardShow: @escaping @MainActor () -> Void = {},
        onKeyboardHide: @escaping @MainActor () -> Void = {},
        onPhase: @escaping @MainActor (_ active: Bool) -> Void = { _ in },
        onRelease: @escaping @MainActor () -> Void
    ) -> some View {
        screen.isCovered = isCovered
        return modifier(SceneScreenWatch(
            screen: screen, onKeyboardShow: onKeyboardShow, onKeyboardHide: onKeyboardHide, onPhase: onPhase, onRelease: onRelease
        ))
    }
}

extension OneShotOverlay {
    /// The watch loop of a layer: asks `start` every half second until it plays here (or another scene, or nothing, takes it),
    /// announces its words once per payload (rule 6: the overlay is hidden from VoiceOver), plays it for `duration`, ends it when
    /// the screen is still clear, and asks again if it was cut and waits to replay (a held one goes once the screen is clear).
    func watch(
        scene: SceneScreen, duration: TimeInterval, start: @MainActor () -> Bool, announce: @MainActor () -> Void
    ) async {
        while !Task.isCancelled, current != nil {
            guard start() else {
                try? await Task.sleep(for: .milliseconds(500))
                continue
            }
            if shouldAnnounce() { announce() }
            let end = Date().addingTimeInterval(duration)
            while !Task.isCancelled, isPlaying(in: scene.id), Date() < end {
                try? await Task.sleep(for: .milliseconds(250))
                screenChanged(for: scene.id, screen: scene.state)
            }
            if isPlaying(in: scene.id) { finish() }
        }
    }
}
