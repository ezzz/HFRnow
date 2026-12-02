import SwiftUI
import UIKit

/// The arrival item and the objects crossing Noël soft, Noël abusé or Spooktober soft, in the band between the bars of one scene
/// (THEMES.md §4 rules 4–9).
/// It asks `NoelCrossingModel` now and then (every 15 s, sooner when the next crossing is due before that, every half second while
/// the sleigh waits: never per frame), draws the
/// crossing only while it runs, and stops it as soon as the keyboard, a sheet, an alert or the lock comes up.
struct NoelCrossingLayer: View {
    let seasonal: SeasonalThemeModel
    let isCovered: @MainActor () -> Bool
    @State private var scene = SceneScreen()

    private var crossings: NoelCrossingModel { seasonal.crossings }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let crossing = crossings.current, crossing.scene == scene.id {
                    CrossingSprite(crossing: crossing)
                        .id(crossing.id)
                    if crossing.isArrival {
                        // An overlay closes on a tap (THEMES.md §4 rule 3); the small objects never take a touch.
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { crossings.finish(crossing.id) }
                    }
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            // Started again when the band is laid out or resized (rotation, split view), so a path fits the area it crosses.
            .task(id: WatchKey(isWatching: isWatching, area: proxy.size)) {
                guard isWatching, proxy.size.width > 0, proxy.size.height > 0 else { return }
                // A divider drag or a Stage Manager resize sends many sizes: ask only once one has held for a moment, so the
                // sleigh is not started and cut again at every size (#840 round 3).
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                await watch(area: proxy.size)
            }
        }
        .accessibilityHidden(true)
        .sceneScreenWatch(
            scene, isCovered: isCovered,
            onKeyboardShow: { crossings.screenChanged(for: scene.id, screen: scene.state) },
            onPhase: { crossings.sceneChanged(scene.id, active: $0) },
            onRelease: { crossings.release(scene: scene.id) }
        )
    }

    /// How long the watch waits before asking again: half a second while the arrival, or Noël abusé's early first crossing once
    /// due (`awaitsFirst`), waits for a clear screen; else 15 s, or just the time left when the next crossing is due sooner than
    /// that (never under a quarter of a second). Any other crossing already due waits for a clear screen at the usual 15 s.
    static func pause(arrivalPending: Bool, remaining: TimeInterval, awaitsFirst: Bool = false) -> Duration {
        if arrivalPending || (awaitsFirst && remaining <= 0) { return .milliseconds(500) }
        guard remaining > 0, remaining < 15 else { return .seconds(15) }
        return .milliseconds(Int((max(remaining, 0.25) * 1000).rounded()))
    }

    /// What restarts the watch.
    private struct WatchKey: Equatable {
        var isWatching: Bool
        var area: CGSize
    }

    /// Something may cross: Noël soft is on, or the sleigh is due.
    private var isWatching: Bool { crossings.shouldWatch(scene: scene.id, theme: seasonal.activeTheme) }

    /// Asks for a crossing until one comes, plays it to its end (or until the screen is no longer clear), and asks again.
    private func watch(area: CGSize) async {
        while !Task.isCancelled {
            seasonal.dropOverlaysOutOfSeason()
            let windowHeight = scene.window.window?.bounds.height ?? area.height
            let items = seasonal.activeTheme?.crossingItems ?? NoelCrossingItem.crossing
            let schedule = seasonal.activeTheme?.crossingSchedule ?? .soft
            if let crossing = crossings.crossing(
                for: scene.id, on: .init(area: area, windowHeight: windowHeight, items: items, schedule: schedule),
                screen: scene.state,
                animationsAllowed: seasonal.animationsAllowed, crossingsOn: seasonal.activeTheme?.hasCrossings == true
            ) {
                // Real time on screen: the model's clock schedules, it does not animate.
                let end = Date().addingTimeInterval(crossing.path.duration)
                while !Task.isCancelled, crossings.current?.id == crossing.id, Date() < end {
                    try? await Task.sleep(for: .milliseconds(250))
                    crossings.screenChanged(for: scene.id, screen: scene.state)
                }
                // Cancelled because the band was resized: the arrival is queued again, not lost. (A scene that goes away has
                // already stopped its crossing in `release(scene:)`, so `interrupt` finds nothing to queue.)
                if Task.isCancelled {
                    crossings.interrupt(crossing.id)
                } else {
                    crossings.finish(crossing.id)
                }
            } else {
                let pause = Self.pause(
                    arrivalPending: crossings.arrivalPending, remaining: crossings.remaining(under: schedule),
                    // Only while it can start: without animations it never does, and the watch keeps its 15 s.
                    awaitsFirst: seasonal.animationsAllowed && crossings.awaitsFirst(under: schedule)
                )
                try? await Task.sleep(for: pause)
            }
        }
    }
}

/// One object on its line, redrawn every frame only while it crosses, from the moment it appears (one view per crossing).
private struct CrossingSprite: View {
    let crossing: NoelCrossingModel.Crossing
    @State private var begin = Date()
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        TimelineView(.animation) { timeline in
            let elapsed = timeline.date.timeIntervalSince(begin)
            if crossing.item == .lightning {
                lightning(at: elapsed)
            } else {
                art(at: elapsed)
            }
        }
        .allowsHitTesting(false)
    }

    /// The bolt, only while one of the five flashes is on (THEMES.md §4 rule 4).
    @ViewBuilder private func lightning(at elapsed: TimeInterval) -> some View {
        if let flash = LightningStrike.visibleFlash(at: elapsed, in: crossing.flashes) {
            Image(crossing.item.assetName)
                .resizable()
                .frame(width: crossing.size.width, height: crossing.size.height)
                .samainRim(scheme)
                .position(flash.center)
        }
    }

    private func art(at elapsed: TimeInterval) -> some View {
        Image(crossing.item.assetName)
            .resizable()
            .frame(width: crossing.size.width, height: crossing.size.height)
            .samainRim(scheme, enabled: crossing.item.isSamain)
            // One image holds the sleigh and its reindeer: the mirror turns them as a whole (THEMES.md §6 rule 3).
            .scaleEffect(x: crossing.path.mirrored ? -1 : 1, y: 1)
            .rotationEffect(.radians(crossing.path.rotation))
            .position(crossing.path.point(at: elapsed / crossing.path.duration))
    }
}
