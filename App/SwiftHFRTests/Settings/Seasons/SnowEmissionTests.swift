import CoreGraphics
import Foundation
@testable import SwiftHFR
import Testing
import UIKit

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

    /// #1628: flakes leave the emitter downwards. A `CAEmitterLayer` measures the direction from the x axis, so `.pi` is down the
    /// screen and `.pi / 2` is sideways: with the latter every flake flew along the top edge, a thin strip of snow (measured on the
    /// simulator: flakes stayed within about 25 pt of the band's top at any velocity).
    @Test func flakesLeaveTheEmitterDownwards() throws {
        let view = SnowEmitterUIView(frame: CGRect(x: 0, y: 0, width: 390, height: 600))
        view.apply(color: .white, paused: false)
        view.layoutIfNeeded()
        let state = try #require(view.emitterState)
        #expect(SnowEmission.emissionLongitude == .pi)
        #expect(abs(Double(state.longitude) - Double.pi) < 1e-6)
    }

    /// #1628: a view laid out small first (SwiftUI proposes 20 x 0 then a 26 pt band before the real one) and then full size falls
    /// at the full band's speed, and every flake crosses the whole height.
    @Test func aViewLaidOutSmallThenFullFallsAtTheFullBandsSpeed() throws {
        let view = SnowEmitterUIView(frame: CGRect(x: 0, y: 0, width: 240, height: 26))
        view.apply(color: .white, paused: false)
        view.layoutIfNeeded()
        view.frame = CGRect(x: 0, y: 0, width: 390, height: 600)
        view.setNeedsLayout()
        view.layoutIfNeeded()
        let state = try #require(view.emitterState)
        let expected = try #require(SnowEmission(size: CGSize(width: 390, height: 600)))
        #expect(abs(Double(state.velocity) - expected.velocity) < 0.5)
        #expect(state.frame.height == 600)
        // The slowest flake lives long enough to cross the band.
        #expect(Double(state.lifetime) * Double(state.velocity) > 600)
    }

    /// #1628, on the rendered pixels: flakes reach the lower part of the band. With the direction at `.pi / 2` they flew along the
    /// top edge and none was ever below it. The band is hosted in a real window and drawn after a few seconds of falling.
    @Test func flakesAreDrawnInTheLowerPartOfTheBand() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 300, height: 600)
        let view = SnowEmitterUIView(frame: window.bounds)
        window.addSubview(view)
        window.isHidden = false
        view.apply(color: .black, paused: false)
        view.layoutIfNeeded()
        try await Task.sleep(for: .seconds(2))
        let lower = CGRect(x: 0, y: 300, width: 300, height: 300)
        let renderer = UIGraphicsImageRenderer(size: window.bounds.size)
        let image = renderer.image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        let drawn = Self.drawnPixels(of: image, in: lower)
        window.isHidden = true
        #expect(drawn > 0, "no flake drawn in the lower half of the band")
    }

    /// Pixels of `rect` that are not the window's clear background (black flakes on a transparent or white window).
    private static func drawnPixels(of image: UIImage, in rect: CGRect) -> Int {
        guard let cgImage = image.cgImage else { return 0 }
        let scale = image.scale
        let crop = CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
        guard let part = cgImage.cropping(to: crop) else { return 0 }
        let width = part.width, height = part.height
        var data = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return 0 }
        context.draw(part, in: CGRect(x: 0, y: 0, width: width, height: height))
        return stride(from: 0, to: data.count, by: 4).filter { data[$0 + 3] > 0 && data[$0] < 200 }.count
    }
}
