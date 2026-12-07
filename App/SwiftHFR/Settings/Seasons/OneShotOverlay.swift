import Foundation
import Observation

/// What a one-shot seasonal overlay carries: the scene playing it and whether its words were announced. The Noël packing and the
/// Fête nationale share the state machine below; a season adds a payload, a layout and an art file, not a third copy (#1542).
protocol OneShotPayload: Equatable {
    /// The scene playing it; nil while it waits.
    var scene: UUID? { get set }
    /// The words were announced to VoiceOver, by whichever scene played it.
    var announced: Bool { get set }
    /// Cut for good by a late screen change but still drawn (the packing's theme): it is no longer playing and goes once its
    /// scene's screen is clear again. Always false for an overlay that is simply over when cut.
    var isHeld: Bool { get }
    /// What a cut after the replay window does to a payload that `holdsAfterLateCut`.
    mutating func hold()
    /// A late cut holds the payload (`hold()`) instead of ending it.
    static var holdsAfterLateCut: Bool { get }
}

extension OneShotPayload {
    var isHeld: Bool { false }
    mutating func hold() {}
    static var holdsAfterLateCut: Bool { false }
}

/// A seasonal overlay that plays once in one active scene, on a clear screen (THEMES.md §4 rules 3 and 5): which scene plays it,
/// the replay of a run cut in its first second, the announcement made once and the end. One per app.
@MainActor
@Observable
final class OneShotOverlay<Payload: OneShotPayload> {
    /// Cut this soon after it started (an alert of the same launch, a window resized away), an overlay waits and plays again, at
    /// most `maxReplays` times; cut later, it is over (or held).
    static var replayWindow: TimeInterval { 1 }
    static var maxReplays: Int { 2 }

    /// The overlay waiting, playing or held; nil once done.
    private(set) var current: Payload?
    /// It is on screen.
    var isPlaying: Bool { current.map { $0.scene != nil && !$0.isHeld } ?? false }

    /// It plays in `scene` now.
    func isPlaying(in scene: UUID) -> Bool { isPlaying && current?.scene == scene }

    @ObservationIgnored private let now: @MainActor () -> Date
    /// The scenes active now: only one of them plays it (iPad: another window's phase never ends it).
    @ObservationIgnored private var activeScenes: Set<UUID> = []
    /// When it started on screen.
    @ObservationIgnored private var startedAt: Date?
    @ObservationIgnored private var replays = 0

    /// An overlay on the clock `now` (the tests move it by hand).
    init(now: @escaping @MainActor () -> Date = { Date() }) {
        self.now = now
    }

    /// `payload` waits for a clear screen.
    func queue(_ payload: Payload) {
        current = payload
        replays = 0
    }

    /// The one out-of-season rule of every seasonal overlay (#1600): a payload that is not playing (waiting, or held) goes once
    /// its window is over (`inSeason` false: the 14 July is over behind the keyboard, the packing days are over). What plays is
    /// never cut by it: it finishes. The Fête nationale, the packing and the scheduler's activation all ask here.
    func dropIfOutOfSeason(inSeason: Bool) {
        if !inSeason, !isPlaying { current = nil }
    }

    /// `scene` became active (`true`) or left. What plays there stops when it leaves: replayed if it had only just begun,
    /// otherwise over, held or not (the rebuild happens off screen).
    func sceneChanged(_ scene: UUID, active: Bool) {
        if active {
            activeScenes.insert(scene)
        } else {
            activeScenes.remove(scene)
            guard current?.scene == scene else { return }
            if current?.isHeld == false, canReplay { replay() } else { current = nil }
        }
    }

    /// The payload `scene` may play now: the one it already plays, or the waiting one once `scene` is active, `screen` is clear
    /// and no other scene plays it. Animations turned off before it played drop it. A held payload goes when its scene asks with
    /// a clear screen; the call then returns nil. A caller whose season can end while the payload waits asks
    /// `dropIfOutOfSeason` first.
    func start(for scene: UUID, screen: SeasonalThemeModel.ScreenState, animationsAllowed: Bool) -> Payload? {
        guard let current else { return nil }
        if current.isHeld {
            if current.scene == scene, screen.allowsAlert { self.current = nil }
            return nil
        }
        if let playing = current.scene { return playing == scene ? current : nil }
        guard animationsAllowed else {
            self.current = nil
            return nil
        }
        guard activeScenes.contains(scene), screen.allowsAlert else { return nil }
        self.current?.scene = scene
        startedAt = now()
        return self.current
    }

    /// `scene`'s screen changed: it stops as soon as the keyboard, a sheet, an alert or the lock comes up (rule 5); in its first
    /// second it waits to play again, later it is over, or held when its payload keeps the theme drawn.
    func screenChanged(for scene: UUID, screen: SeasonalThemeModel.ScreenState) {
        guard !screen.allowsAlert, isPlaying(in: scene) else { return }
        if canReplay {
            replay()
        } else if Payload.holdsAfterLateCut {
            current?.hold()
        } else {
            current = nil
        }
    }

    /// Its words are to be announced now: true once per payload, whichever scene plays it and however often it is replayed
    /// (rule 6: the overlay is hidden, its sentence is spoken once).
    func shouldAnnounce() -> Bool {
        guard let current, !current.announced else { return false }
        self.current?.announced = true
        return true
    }

    /// It played to its end on a clear screen, or was tapped away (rule 3).
    func finish() {
        current = nil
    }

    /// `scene` went away while it played: it stops, as when it leaves.
    func release(scene: UUID) {
        sceneChanged(scene, active: false)
    }

    /// It was cut in its first `replayWindow`, with replays left.
    private var canReplay: Bool {
        guard let startedAt else { return false }
        return now().timeIntervalSince(startedAt) < Self.replayWindow && replays < Self.maxReplays
    }

    /// It waits to play again.
    private func replay() {
        replays += 1
        current?.scene = nil
    }
}
