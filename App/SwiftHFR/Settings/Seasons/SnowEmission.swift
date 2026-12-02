import CoreGraphics
import Foundation

/// Noël soft's falling snow as pure numbers (LOT-166, #1616): what a `CAEmitterLayer` is given for a band of a given size, so the
/// render server animates the flakes and the main thread does nothing per frame, scrolling or not. Flakes are drawn procedurally
/// (no art file is shipped: legacy's `SuperHFRplus/Assets/UI/snow/` frames have no stated origin or licence).
nonisolated struct SnowEmission: Equatable, Sendable {
    /// Flakes in view at once: few and slow, « neige légère » (THEMES.md §2).
    static let flakeCount = 28
    /// Fraction of the band's height a flake falls per second, slowest to fastest (the former `SnowField`'s 0.04 + 0.05 × random).
    static let speedFractions: ClosedRange<Double> = 0.04...0.09
    /// A flake's radius in points, smallest to largest.
    static let radii: ClosedRange<Double> = 1.5...3
    /// A flake's opacity, faintest to strongest: the snow stays behind the text in importance.
    static let opacities: ClosedRange<Double> = 0.55...0.90
    /// The direction a flake leaves the emitter in, in radians. `.pi` sends flakes down the screen. #1619 had `.pi / 2`, which flew
    /// them sideways along the band's top edge: a thin strip of snow instead of the band (#1628; measured on the simulator, where
    /// flakes stayed within about 25 pt of the top at any velocity and filled the band with `.pi`).
    static let emissionLongitude = Double.pi
    /// Sideways drift of a flake as an angle either side of straight down, in radians.
    static let drift = 0.15
    /// Diameter in points of the one image every flake scales from (the largest flake).
    static let imageDiameter = radii.upperBound * 2

    /// The band the flakes fall through, in points.
    let size: CGSize

    /// Nil for an empty or invalid band: no emitter is built.
    init?(size: CGSize) {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return nil }
        self.size = size
    }

    /// Mean fall speed in points per second.
    var velocity: Double { Self.mean(Self.speedFractions) * size.height }
    /// How far the speeds differ either side of the mean, in points per second.
    var velocityRange: Double { Self.halfWidth(Self.speedFractions) * size.height }
    /// Seconds a flake lives: long enough for the slowest, at the widest drift angle, to cross the band (its clip ends the others).
    var lifetime: Double { size.height / (Self.speedFractions.lowerBound * size.height * cos(Self.drift)) }
    /// Flakes born per second so that `flakeCount` are in view on average: each stays in view `height / meanSpeed` seconds.
    var birthRate: Double { Double(Self.flakeCount) * Self.mean(Self.speedFractions) }
    /// Scale of the flake image (diameter `imageDiameter`) for the mean radius, and how far it differs either side.
    var scale: Double { Self.mean(Self.radii) / Self.radii.upperBound }
    var scaleRange: Double { Self.halfWidth(Self.radii) / Self.radii.upperBound }
    static var meanOpacity: CGFloat { CGFloat(mean(opacities)) }
    var alphaRange: Double { Self.halfWidth(Self.opacities) }

    /// Whether the flakes stand still: while the scene is not active and in Low Power Mode. A scroll is not a reason (#1616,
    /// THEMES.md §4 rule 8): the flakes are a render-server animation, so a scroll costs the main thread nothing and a pause
    /// followed by a resume is what would show as a jump.
    static func isPaused(active: Bool, lowPower: Bool) -> Bool { !active || lowPower }

    /// The `beginTime` that makes a layer paused at `pausedAt` (its own time) carry on from there at `localNow`, its own time of
    /// the moment it resumes (Core Animation's pause and resume, QA1673): the flakes continue where they were, none jumps.
    static func resumedBeginTime(localNow: TimeInterval, pausedAt: TimeInterval) -> TimeInterval { localNow - pausedAt }

    private static func mean(_ range: ClosedRange<Double>) -> Double { (range.lowerBound + range.upperBound) / 2 }
    private static func halfWidth(_ range: ClosedRange<Double>) -> Double { (range.upperBound - range.lowerBound) / 2 }
}
