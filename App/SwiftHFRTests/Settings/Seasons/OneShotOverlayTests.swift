import Foundation
@testable import SwiftHFR
import Testing

/// The one-shot state machine of the seasonal overlays (#1542): scenes, clear screen, replay window, announce once, held payload.
/// `NoelPackingTests` and `FeteNationaleTests` pin the same rules through each model; these pin them on the engine itself, so a
/// third overlay inherits them.
@MainActor
struct OneShotOverlayTests {
    struct Plain: OneShotPayload {
        var scene: UUID?
        var announced = false
    }

    struct Keeper: OneShotPayload {
        var scene: UUID?
        var announced = false
        var held = false
        var isHeld: Bool { held }
        mutating func hold() { held = true }
        static var holdsAfterLateCut: Bool { true }
    }

    final class Clock {
        var now = Date(timeIntervalSince1970: 1_000_000)
    }

    static let clear = SeasonalThemeModel.ScreenState()
    static let keyboard = SeasonalThemeModel.ScreenState(isKeyboardVisible: true)
    let scene = UUID()
    let clock = Clock()

    private func overlay<P: OneShotPayload>(_ type: P.Type = P.self) -> OneShotOverlay<P> {
        let clock = clock
        return OneShotOverlay<P>(now: { clock.now })
    }

    @Test func playsOnceInTheSceneThatAsksFirstOnAClearScreen() {
        let overlay: OneShotOverlay<Plain> = overlay()
        let other = UUID()
        overlay.queue(Plain())
        overlay.sceneChanged(scene, active: true)
        overlay.sceneChanged(other, active: true)
        #expect(overlay.start(for: scene, screen: Self.clear, animationsAllowed: true) != nil)
        #expect(overlay.isPlaying(in: scene))
        #expect(overlay.start(for: other, screen: Self.clear, animationsAllowed: true) == nil)
        #expect(!overlay.isPlaying(in: other))
        overlay.finish()
        #expect(overlay.current == nil)
        #expect(!overlay.isPlaying)
    }

    @Test func waitsWhileTheSceneIsInactiveOrTheScreenIsNotClear() {
        let overlay: OneShotOverlay<Plain> = overlay()
        overlay.queue(Plain())
        #expect(overlay.start(for: scene, screen: Self.clear, animationsAllowed: true) == nil)
        overlay.sceneChanged(scene, active: true)
        #expect(overlay.start(for: scene, screen: Self.keyboard, animationsAllowed: true) == nil)
        #expect(overlay.current?.scene == nil)
        #expect(overlay.start(for: scene, screen: Self.clear, animationsAllowed: true) != nil)
    }

    @Test func withoutAnimationsAWaitingOverlayIsDropped() {
        let overlay: OneShotOverlay<Plain> = overlay()
        overlay.queue(Plain())
        overlay.sceneChanged(scene, active: true)
        #expect(overlay.start(for: scene, screen: Self.clear, animationsAllowed: false) == nil)
        #expect(overlay.current == nil)
    }

    @Test func outOfSeasonAWaitingOverlayNeverStartsButAPlayingOneIsKept() {
        let overlay: OneShotOverlay<Plain> = overlay()
        overlay.queue(Plain())
        overlay.sceneChanged(scene, active: true)
        overlay.dropIfOutOfSeason(inSeason: false)
        #expect(overlay.start(for: scene, screen: Self.clear, animationsAllowed: true) == nil)
        #expect(overlay.current == nil)
        overlay.queue(Plain())
        #expect(overlay.start(for: scene, screen: Self.clear, animationsAllowed: true) != nil)
        // Past midnight while it plays: it finishes, it is not cut.
        overlay.dropIfOutOfSeason(inSeason: false)
        #expect(overlay.start(for: scene, screen: Self.clear, animationsAllowed: true) != nil)
    }

    @Test func aCutInTheFirstSecondReplaysAtMostTwiceThenEnds() {
        let overlay: OneShotOverlay<Plain> = overlay()
        overlay.queue(Plain())
        overlay.sceneChanged(scene, active: true)
        for _ in 1...OneShotOverlay<Plain>.maxReplays {
            #expect(overlay.start(for: scene, screen: Self.clear, animationsAllowed: true) != nil)
            overlay.screenChanged(for: scene, screen: Self.keyboard)
            #expect(overlay.current != nil)
            #expect(overlay.current?.scene == nil)
        }
        #expect(overlay.start(for: scene, screen: Self.clear, animationsAllowed: true) != nil)
        overlay.screenChanged(for: scene, screen: Self.keyboard)
        #expect(overlay.current == nil)
    }

    @Test func aCutAfterTheReplayWindowEndsAtOnce() {
        let overlay: OneShotOverlay<Plain> = overlay()
        overlay.queue(Plain())
        overlay.sceneChanged(scene, active: true)
        _ = overlay.start(for: scene, screen: Self.clear, animationsAllowed: true)
        clock.now.addTimeInterval(OneShotOverlay<Plain>.replayWindow + 1)
        overlay.screenChanged(for: scene, screen: Self.keyboard)
        #expect(overlay.current == nil)
    }

    @Test func anotherScenesScreenNeverCutsIt() {
        let overlay: OneShotOverlay<Plain> = overlay()
        overlay.queue(Plain())
        overlay.sceneChanged(scene, active: true)
        _ = overlay.start(for: scene, screen: Self.clear, animationsAllowed: true)
        overlay.screenChanged(for: UUID(), screen: Self.keyboard)
        #expect(overlay.isPlaying(in: scene))
    }

    @Test func leavingOrReleasingTheSceneStopsIt() {
        let overlay: OneShotOverlay<Plain> = overlay()
        overlay.queue(Plain())
        overlay.sceneChanged(scene, active: true)
        _ = overlay.start(for: scene, screen: Self.clear, animationsAllowed: true)
        clock.now.addTimeInterval(OneShotOverlay<Plain>.replayWindow + 1)
        overlay.release(scene: scene)
        #expect(overlay.current == nil)
    }

    @Test func theWordsAreAnnouncedOncePerPayloadWhateverTheReplays() {
        let overlay: OneShotOverlay<Plain> = overlay()
        #expect(!overlay.shouldAnnounce())
        overlay.queue(Plain())
        overlay.sceneChanged(scene, active: true)
        _ = overlay.start(for: scene, screen: Self.clear, animationsAllowed: true)
        #expect(overlay.shouldAnnounce())
        overlay.screenChanged(for: scene, screen: Self.keyboard)
        _ = overlay.start(for: scene, screen: Self.clear, animationsAllowed: true)
        #expect(!overlay.shouldAnnounce())
    }

    @Test func theOutOfSeasonRuleDropsWhatWaitsAndKeepsWhatPlays() {
        let overlay: OneShotOverlay<Plain> = overlay()
        overlay.queue(Plain())
        overlay.dropIfOutOfSeason(inSeason: true)
        #expect(overlay.current != nil)
        overlay.dropIfOutOfSeason(inSeason: false)
        #expect(overlay.current == nil)
        overlay.queue(Plain())
        overlay.sceneChanged(scene, active: true)
        _ = overlay.start(for: scene, screen: Self.clear, animationsAllowed: true)
        overlay.dropIfOutOfSeason(inSeason: false)
        #expect(overlay.isPlaying(in: scene))
    }

    /// A held payload is not playing: out of season it goes too, as the scheduler's packing rule needs.
    @Test func theOutOfSeasonRuleDropsAHeldPayloadToo() {
        let overlay: OneShotOverlay<Keeper> = overlay()
        overlay.queue(Keeper())
        overlay.sceneChanged(scene, active: true)
        _ = overlay.start(for: scene, screen: Self.clear, animationsAllowed: true)
        clock.now.addTimeInterval(OneShotOverlay<Keeper>.replayWindow + 1)
        overlay.screenChanged(for: scene, screen: Self.keyboard)
        #expect(overlay.current?.held == true)
        overlay.dropIfOutOfSeason(inSeason: true)
        #expect(overlay.current != nil)
        overlay.dropIfOutOfSeason(inSeason: false)
        #expect(overlay.current == nil)
    }

    @Test func aHeldPayloadStaysDrawnUntilItsSceneIsClearAgain() {
        let overlay: OneShotOverlay<Keeper> = overlay()
        overlay.queue(Keeper())
        overlay.sceneChanged(scene, active: true)
        _ = overlay.start(for: scene, screen: Self.clear, animationsAllowed: true)
        clock.now.addTimeInterval(OneShotOverlay<Keeper>.replayWindow + 1)
        overlay.screenChanged(for: scene, screen: Self.keyboard)
        #expect(overlay.current?.held == true)
        #expect(!overlay.isPlaying)
        #expect(overlay.start(for: scene, screen: Self.keyboard, animationsAllowed: true) == nil)
        #expect(overlay.current != nil)
        #expect(overlay.start(for: scene, screen: Self.clear, animationsAllowed: true) == nil)
        #expect(overlay.current == nil)
    }
}
