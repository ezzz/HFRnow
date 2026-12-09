import Foundation
import HFRStorage

/// The 14 July of THEMES.md §5 on local dates: Gregorian whatever the device's calendar, in the zone of the moment.
enum FeteNationaleCalendar {
    /// `date` is the 14th of July in `calendar`'s time zone.
    static func isFeteNationale(_ date: Date, in calendar: Calendar) -> Bool {
        let parts = NoelCalendar.gregorian(in: calendar.timeZone).dateComponents([.month, .day], from: date)
        return parts.month == 7 && parts.day == 14
    }

    /// The Gregorian year of `date`: the key of the day's overlay.
    static func year(of date: Date, in calendar: Calendar) -> Int {
        NoelCalendar.gregorian(in: calendar.timeZone).component(.year, from: date)
    }
}

// New, no legacy counterpart @ 87fe0d1c (GAP row of LOT-194, class b·operator). Same model as `NoelPackingModel` (LOT-166).
/// The 14 July overlay (THEMES.md §5), one for the app: on the first activation of the day, with animations allowed, a bust of
/// Marianne and fireworks play for `duration` in one active scene, on a clear screen (rule 5), once per year and device. Without
/// animations (Reduce Motion, « Animations de saison » off) nothing is queued and the day counts as seen.
@MainActor
final class FeteNationaleModel {
    /// One overlay, waiting for a clear screen or playing in `scene`.
    struct Show: OneShotPayload {
        /// The year of the 14 July.
        let year: Int
        /// The scene playing it; nil while it waits.
        var scene: UUID?
        /// « Fête nationale » was announced to VoiceOver, by whichever scene played it.
        var announced = false
    }

    /// How long it plays: 3–5 s (THEMES.md §4 rule 3).
    static let duration: TimeInterval = 4
    /// Cut in its first `OneShotOverlay.replayWindow` it waits and plays again, at most this many times; cut later, it is over.
    static let maxReplays = OneShotOverlay<Show>.maxReplays

    /// The scenes, the replay and the announcement: the state machine every one-shot overlay shares; its layer runs `watch`.
    let overlay: OneShotOverlay<Show>

    /// The overlay waiting or playing; nil once done.
    var current: Show? { overlay.current }
    /// The overlay is on screen.
    var isPlaying: Bool { overlay.isPlaying }

    /// The overlay plays in `scene` now.
    func isPlaying(in scene: UUID) -> Bool { overlay.isPlaying(in: scene) }

    private let store: any SettingsStore
    private let now: @MainActor () -> Date
    private let timeZone: @MainActor () -> TimeZone

    /// A model on `store` and the clock `now` (the tests move it by hand).
    init(
        store: any SettingsStore, now: @escaping @MainActor () -> Date = { Date() },
        timeZone: @escaping @MainActor () -> TimeZone = { .autoupdatingCurrent }
    ) {
        self.store = store
        self.now = now
        self.timeZone = timeZone
        overlay = OneShotOverlay(now: now)
    }

    /// A scene became active: the first activation of the 14th, once per year, queues the overlay when animations are allowed.
    /// Any other day drops an overlay still waiting for a clear screen.
    func sceneDidBecomeActive(animationsAllowed: Bool) {
        let inSeason = isFeteNationale(now())
        overlay.dropIfOutOfSeason(inSeason: inSeason)
        guard inSeason else { return }
        let calendar = NoelCalendar.gregorian(in: timeZone())
        let year = FeteNationaleCalendar.year(of: now(), in: calendar)
        guard !store.value(for: SettingKey.feteNationaleShown(year: year)) else { return }
        store.set(true, for: SettingKey.feteNationaleShown(year: year))
        guard animationsAllowed else { return }
        overlay.queue(Show(year: year))
    }

    /// `scene` became active (`true`) or left. The overlay playing there stops when it leaves (replayed if it had only begun).
    func sceneChanged(_ scene: UUID, active: Bool) { overlay.sceneChanged(scene, active: active) }

    /// The overlay `scene` may play now (see `OneShotOverlay.start`). Waiting behind the keyboard past midnight, the day is over:
    /// the overlay is dropped (not while it plays).
    func start(for scene: UUID, screen: SeasonalThemeModel.ScreenState, animationsAllowed: Bool) -> Show? {
        overlay.dropIfOutOfSeason(inSeason: isFeteNationale(now()))
        return overlay.start(for: scene, screen: screen, animationsAllowed: animationsAllowed)
    }

    /// `scene`'s screen changed: the overlay stops as soon as the keyboard, a sheet, an alert or the lock comes up (rule 5); in
    /// its first second it waits to play again, later it is over.
    func screenChanged(for scene: UUID, screen: SeasonalThemeModel.ScreenState) {
        overlay.screenChanged(for: scene, screen: screen)
    }

    /// The words are to be announced now: true once per overlay (rule 6).
    func shouldAnnounce() -> Bool { overlay.shouldAnnounce() }

    /// The overlay played to its end on a clear screen, or was tapped away.
    func finish() { overlay.finish() }

    /// `scene` went away while it played: the overlay stops, as when it leaves.
    func release(scene: UUID) { overlay.release(scene: scene) }

    /// `date` is the 14th of July in the zone of the moment.
    private func isFeteNationale(_ date: Date) -> Bool {
        FeteNationaleCalendar.isFeteNationale(date, in: NoelCalendar.gregorian(in: timeZone()))
    }
}
