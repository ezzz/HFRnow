import Foundation

/// The elves of the packing (THEMES.md §5), one for the app: on the first launch 27/12–02/01 with a Noël theme on and animations
/// allowed, the scheduler has already restored the user's theme in the store (a kill meanwhile loses nothing); this keeps the
/// seasonal theme drawn until the elves have taken it down, at most `duration` (THEMES.md §4 rule 3), in one active scene, on a
/// clear screen (rule 5). Without animations nothing is queued and the user's theme shows at once.
@MainActor
final class NoelPackingModel {
    /// One packing, waiting for a clear screen or playing in `scene`.
    struct Packing: OneShotPayload {
        /// The season being packed.
        let year: Int
        /// The seasonal theme still drawn until the elves are done.
        let theme: SeasonalTheme
        /// The scene playing it; nil while it waits.
        var scene: UUID?
        /// « Allez on remballe » was announced to VoiceOver, by whichever scene played it.
        var announced = false
        /// Cut for good while `scene` played it: the elves are gone but the theme stays drawn, so the screens it wraps do not
        /// change look while the keyboard, a sheet or an alert comes up (before #1673 the change of fill also gave them a new
        /// identity). It goes once `scene`'s screen is clear again, or when `scene` leaves.
        var held = false

        var isHeld: Bool { held }
        mutating func hold() { held = true }
        static var holdsAfterLateCut: Bool { true }
    }

    /// How long the elves play: within the 5 s of an overlay (THEMES.md §4 rule 3).
    static let duration: TimeInterval = 4.5
    /// Elves cut in their first `OneShotOverlay.replayWindow` wait and play again, at most this many times; cut later, they are
    /// done: the theme is held until the screen is clear, then goes.
    static let maxReplays = OneShotOverlay<Packing>.maxReplays

    /// The scenes, the replay and the announcement: the state machine every one-shot overlay shares; its layer runs `watch`.
    let overlay: OneShotOverlay<Packing>

    /// The packing waiting, playing or held; nil once done.
    var current: Packing? { overlay.current }
    /// The elves are on screen.
    var isPlaying: Bool { overlay.isPlaying }
    /// The decorations are hidden: they fade when the elves start and stay hidden while the theme is held after a cut.
    var hidesDecorations: Bool { current?.scene != nil }

    /// The elves play in `scene` now.
    func isPlaying(in scene: UUID) -> Bool { overlay.isPlaying(in: scene) }

    /// A packing model on the clock `now` (the tests move it by hand).
    init(now: @escaping @MainActor () -> Date = { Date() }) {
        overlay = OneShotOverlay(now: now)
    }

    /// The scheduler packed `theme` of season `year` with animations allowed: it stays drawn until the elves have played.
    func queue(year: Int, theme: SeasonalTheme) {
        overlay.queue(Packing(year: year, theme: theme))
    }

    /// `scene` became active (`true`) or left. Elves playing there stop when it leaves (replayed if they had only just begun).
    func sceneChanged(_ scene: UUID, active: Bool) { overlay.sceneChanged(scene, active: active) }

    /// The packing `scene` may play now (see `OneShotOverlay.start`). A held theme goes when its scene asks with a clear screen;
    /// the call then returns nil.
    func start(for scene: UUID, screen: SeasonalThemeModel.ScreenState, animationsAllowed: Bool) -> Packing? {
        overlay.start(for: scene, screen: screen, animationsAllowed: animationsAllowed)
    }

    /// `scene`'s screen changed: the elves stop as soon as the keyboard, a sheet, an alert or the lock comes up (rule 5);
    /// in their first second they wait to play again, later the theme is held until the screen is clear.
    func screenChanged(for scene: UUID, screen: SeasonalThemeModel.ScreenState) {
        overlay.screenChanged(for: scene, screen: screen)
    }

    /// The packing's words are to be announced now: true once per packing (rule 6).
    func shouldAnnounce() -> Bool { overlay.shouldAnnounce() }

    /// The elves are done on a clear screen, or were tapped away (THEMES.md §4 rule 3): the user's theme shows.
    func finish() { overlay.finish() }

    /// `scene` went away while its elves played: they stop, as when it leaves.
    func release(scene: UUID) { overlay.release(scene: scene) }
}
