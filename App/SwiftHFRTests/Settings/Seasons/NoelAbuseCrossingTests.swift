import CoreGraphics
import Foundation
import HFRStorage
@testable import SwiftHFR
import Testing

/// #1617 (operator, 2026-12-02; THEMES.md §4 rule 4 amended): Noël abusé's objects cross too, more often than the soft themes':
/// one 2 s after the launch, then one every 10–20 min of foreground time, still only on a clear screen and with animations allowed.
/// Clock and random numbers are the tests' own: no waiting.
@MainActor
struct NoelAbuseCrossingTests {
    static let area = CGSize(width: 402, height: 650)
    let clock = SeasonTestClock(5, 12, 2026)
    let scene = UUID()

    private func model(_ random: [Double] = [0]) -> NoelCrossingModel {
        NoelCrossingModel(now: { clock.now }, random: ScriptedRandom(random), haptics: HapticRecorder().feedback())
    }

    private func ask(
        _ model: NoelCrossingModel, schedule: CrossingSchedule = .noelAbuse,
        screen: SeasonalThemeModel.ScreenState = SeasonalThemeModel.ScreenState(), animations: Bool = true
    ) -> NoelCrossingModel.Crossing? {
        model.crossing(
            for: scene, on: .init(area: Self.area, windowHeight: 874, schedule: schedule), screen: screen,
            animationsAllowed: animations, crossingsOn: true
        )
    }

    @Test func noelAbuseCrossesWithNoelSoftsItemsOnItsOwnSchedule() {
        #expect(SeasonalTheme.noelAbuse.hasCrossings)
        #expect(SeasonalTheme.noelAbuse.crossingItems == NoelCrossingItem.crossing)
        #expect(SeasonalTheme.noelAbuse.crossingSchedule == .noelAbuse)
        #expect(SeasonalTheme.noelSoft.crossingSchedule == .soft && SeasonalTheme.spooktoberSoft.crossingSchedule == .soft)
        #expect(!SeasonalTheme.spooktoberAbuse.hasCrossings)
        #expect(model().shouldWatch(scene: scene, theme: .noelAbuse))
    }

    @Test func theSchedulesKeepTheirRanges() {
        #expect(CrossingSchedule.soft == CrossingSchedule(first: nil, minGap: 20 * 60, maxGap: 90 * 60))
        #expect(CrossingSchedule.noelAbuse == CrossingSchedule(first: 2, minGap: 10 * 60, maxGap: 20 * 60))
        #expect(CrossingSchedule.noelAbuse.gap(draw: 0) == 10 * 60)
        #expect(CrossingSchedule.noelAbuse.gap(draw: 0.5) == 15 * 60)
        #expect(CrossingSchedule.noelAbuse.gap(draw: 1) == 20 * 60)
        // A draw outside 0...1 never leaves the range.
        #expect(CrossingSchedule.noelAbuse.gap(draw: 3) == 20 * 60 && CrossingSchedule.noelAbuse.gap(draw: -1) == 10 * 60)
    }

    @Test func theFirstCrossesTwoSecondsAfterTheLaunch() throws {
        let crossings = model()
        crossings.sceneChanged(scene, active: true)
        clock.now += 1.9
        #expect(ask(crossings) == nil)
        #expect(abs(crossings.remaining(under: .noelAbuse) - 0.1) < 0.001)
        clock.now += 0.1
        let crossing = try #require(ask(crossings))
        #expect(!crossing.isArrival)
        #expect(crossing.size.height == NoelCrossingModel.itemHeight)
    }

    @Test func thenOneEveryTenToTwentyMinutes() throws {
        let crossings = model([0])
        crossings.sceneChanged(scene, active: true)
        clock.now += 2
        let first = try #require(ask(crossings))
        crossings.finish(first.id)
        // The early one is spent: the next waits a whole gap, 10 min at the shortest draw.
        #expect(crossings.due(under: .noelAbuse) == 10 * 60)
        clock.now += 9.9 * 60
        #expect(ask(crossings) == nil)
        clock.now += 0.1 * 60
        let second = try #require(ask(crossings))
        crossings.finish(second.id)
        clock.now += 9.9 * 60
        #expect(ask(crossings) == nil)
    }

    /// The soft themes keep rule 4 as it was: nothing in the first 20 minutes.
    @Test func theSoftThemesHaveNoEarlyCrossing() {
        let crossings = model([0])
        crossings.sceneChanged(scene, active: true)
        clock.now += 3
        #expect(ask(crossings, schedule: .soft) == nil)
        #expect(crossings.remaining(under: .soft) == 20 * 60 - 3)
    }

    /// The early one waits like any crossing for a clear screen (rule 5), and never comes without animations (rules 1–2).
    @Test func theEarlyOneWaitsForAClearScreenAndAnimations() {
        let crossings = model()
        crossings.sceneChanged(scene, active: true)
        clock.now += 3
        #expect(ask(crossings, screen: SeasonalThemeModel.ScreenState(isKeyboardVisible: true)) == nil)
        #expect(ask(crossings, screen: SeasonalThemeModel.ScreenState(isPresenting: true)) == nil)
        #expect(ask(crossings, animations: false) == nil)
        #expect(ask(crossings) != nil)
    }

    /// The arrival sleigh of the season's first launch is the launch's first crossing: the next waits a whole gap.
    @Test func theArrivalCountsAsTheFirstCrossing() throws {
        let crossings = model()
        crossings.queueArrival()
        crossings.sceneChanged(scene, active: true)
        let arrival = try #require(ask(crossings))
        #expect(arrival.isArrival)
        crossings.finish(arrival.id)
        clock.now += 3
        #expect(ask(crossings) == nil)
        #expect(crossings.due(under: .noelAbuse) == 10 * 60)
    }

    /// The layer asks again in time for the 2 s crossing, and no more often than before once a crossing is due.
    @Test func theWatchWaitsOnlyAsLongAsTheNextCrossing() {
        #expect(NoelCrossingLayer.pause(arrivalPending: true, remaining: 1) == .milliseconds(500))
        #expect(NoelCrossingLayer.pause(arrivalPending: false, remaining: 1.7) == .milliseconds(1700))
        #expect(NoelCrossingLayer.pause(arrivalPending: false, remaining: 0.1) == .milliseconds(250))
        #expect(NoelCrossingLayer.pause(arrivalPending: false, remaining: 0) == .seconds(15))
        #expect(NoelCrossingLayer.pause(arrivalPending: false, remaining: 20 * 60) == .seconds(15))
        // Noël abusé's early one, due but held back (the lock, the keyboard): asked again every half second, not 15 s later.
        #expect(NoelCrossingLayer.pause(arrivalPending: false, remaining: 0, awaitsFirst: true) == .milliseconds(500))
        #expect(NoelCrossingLayer.pause(arrivalPending: false, remaining: 1.7, awaitsFirst: true) == .milliseconds(1700))
    }

    @Test func theEarlyOneIsAwaitedUntilSomethingCrosses() throws {
        let crossings = model()
        #expect(crossings.awaitsFirst(under: .noelAbuse))
        #expect(!crossings.awaitsFirst(under: .soft))
        crossings.sceneChanged(scene, active: true)
        clock.now += 2
        let first = try #require(ask(crossings))
        #expect(!crossings.awaitsFirst(under: .noelAbuse))
        crossings.finish(first.id)
    }

    private static func source(_ path: String) throws -> String {
        try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appending(path: "SwiftHFR/\(path)"),
            encoding: .utf8
        )
    }

    /// What reaches the screen: the layer asks with the active theme's schedule and pause, and the app-root overlay draws the snow,
    /// drifts and fir for both Noël themes (a revert to `.noelSoft` or to the default schedule fails here).
    @Test func theLayersUseTheThemesScheduleAndBothNoelThemesDrawTheSnow() throws {
        let layer = try Self.source("Settings/Seasons/NoelCrossingLayer.swift")
        #expect(layer.contains("let schedule = seasonal.activeTheme?.crossingSchedule ?? .soft"))
        #expect(layer.contains("items: items, schedule: schedule)"))
        #expect(layer.contains("awaitsFirst: seasonal.animationsAllowed && crossings.awaitsFirst(under: schedule)"))
        let root = try Self.source("Settings/Seasons/SeasonalDecorations.swift")
        #expect(root.contains("if model.drawsNoelSnow {"))
        #expect(!root.contains("drawnTheme == .noelSoft"))
    }
}
