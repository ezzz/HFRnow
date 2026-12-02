import CoreGraphics
import Foundation
@testable import SwiftHFR
import Testing

/// Noël soft's falling snow (LOT-166, #1616): a Core Animation emitter given light, slow flakes that cross the whole band, and a
/// pause that depends on the scene and Low Power Mode only, never on a scroll.
struct SnowEmissionTests {
    private static let band = CGSize(width: 390, height: 600)

    @Test func anEmptyOrInvalidBandHasNoEmission() {
        #expect(SnowEmission(size: .zero) == nil)
        #expect(SnowEmission(size: CGSize(width: 100, height: 0)) == nil)
        #expect(SnowEmission(size: CGSize(width: CGFloat.nan, height: 100)) == nil)
        #expect(SnowEmission(size: Self.band) != nil)
    }

    @Test func theSnowIsLightSmallAndSlow() {
        #expect(SnowEmission.flakeCount <= 30)
        #expect(SnowEmission.radii.upperBound <= 3)
        #expect(SnowEmission.opacities.upperBound < 1)
        #expect(SnowEmission.speedFractions.upperBound < 0.1)
    }

    /// Born at a rate that keeps about `flakeCount` in view: each is in view for the height over its speed.
    @Test(arguments: [CGSize(width: 390, height: 600), CGSize(width: 820, height: 1000), CGSize(width: 300, height: 150)])
    func aboutTheFlakeCountIsInViewWhateverTheBandsSize(size: CGSize) throws {
        let emission = try #require(SnowEmission(size: size))
        let inView = emission.birthRate * size.height / emission.velocity
        #expect(abs(inView - Double(SnowEmission.flakeCount)) < 1)
    }

    /// The slowest flake lives until it has crossed the band, so none disappears inside it; the band's clip ends the others.
    @Test func everyFlakeLivesUntilItHasCrossedTheBand() throws {
        let emission = try #require(SnowEmission(size: Self.band))
        let slowest = emission.velocity - emission.velocityRange
        #expect(slowest > 0)
        #expect(emission.lifetime * slowest * cos(SnowEmission.drift) >= Self.band.height - 0.001)
    }

    @Test func flakeScaleAndOpacityStayInsideTheirRanges() throws {
        let emission = try #require(SnowEmission(size: Self.band))
        let diameter = SnowEmission.imageDiameter
        #expect(abs((emission.scale - emission.scaleRange) * diameter / 2 - SnowEmission.radii.lowerBound) < 0.001)
        #expect(abs((emission.scale + emission.scaleRange) * diameter / 2 - SnowEmission.radii.upperBound) < 0.001)
        #expect(abs(Double(SnowEmission.meanOpacity) - emission.alphaRange - SnowEmission.opacities.lowerBound) < 0.001)
        #expect(abs(Double(SnowEmission.meanOpacity) + emission.alphaRange - SnowEmission.opacities.upperBound) < 0.001)
    }

    /// The only pauses: the scene is not active, Low Power Mode. There is no scroll input to pause on (#1616).
    @Test(arguments: [(true, false, false), (false, false, true), (true, true, true), (false, true, true)])
    func snowPausesWhenInactiveOrInLowPowerOnly(active: Bool, lowPower: Bool, paused: Bool) {
        #expect(SnowEmission.isPaused(active: active, lowPower: lowPower) == paused)
    }

    /// A pause followed by a resume carries on from the paused instant: at the resume the layer's time is what it was when it
    /// stopped, and from there it advances with the wall clock, whatever the length of the pause (no jump).
    @Test(arguments: [0.5, 30.0, 3600.0])
    func aResumeContinuesFromTheInstantThePauseStoppedAt(pauseLength: Double) {
        let pausedAt = 12.0
        // The layer's own time right after `beginTime = 0, timeOffset = 0, speed = 1` is the wall clock's.
        let localNow = 5000.0 + pauseLength
        let begin = SnowEmission.resumedBeginTime(localNow: localNow, pausedAt: pausedAt)
        func layerTime(atWallClock wall: Double) -> Double { wall - begin }
        #expect(abs(layerTime(atWallClock: localNow) - pausedAt) < 1e-9)
        #expect(abs(layerTime(atWallClock: localNow + 2) - (pausedAt + 2)) < 1e-9)
    }
}

/// The real emitter view: the layer's clock stands still while paused and carries on from there when resumed (#1616).
@MainActor
struct SnowEmitterViewTests {
    private func view() -> SnowEmitterUIView {
        let view = SnowEmitterUIView(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        view.apply(color: .white, paused: false)
        view.setNeedsLayout()
        view.layoutIfNeeded()
        return view
    }

    @Test func aResumeContinuesFromTheInstantThePauseStoppedAt() async throws {
        let view = view()
        // Warmed up: it starts one lifetime in, never empty.
        #expect(view.emitterLocalTime > 20)
        view.apply(color: .white, paused: true)
        let frozen = view.emitterLocalTime
        try await Task.sleep(for: .milliseconds(400))
        #expect(abs(view.emitterLocalTime - frozen) < 0.001)
        view.apply(color: .white, paused: false)
        // Not the 0.4 s of the pause: the clock resumes where it stopped.
        #expect(abs(view.emitterLocalTime - frozen) < 0.1)
        try await Task.sleep(for: .milliseconds(300))
        #expect(view.emitterLocalTime - frozen > 0.25)
    }

    @Test func aResizeKeepsTheFlakesInTheAir() async throws {
        let view = view()
        try await Task.sleep(for: .milliseconds(300))
        let before = view.emitterLocalTime
        view.frame.size.height = 560
        view.setNeedsLayout()
        view.layoutIfNeeded()
        // A rebuild restarts the clock at one lifetime (about 25.3 s), 0.3 s behind where it was; a retune leaves it running.
        #expect(view.emitterLocalTime >= before)
    }
}
