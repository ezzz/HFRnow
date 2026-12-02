import SwiftUI
import UIKit

/// The falling flakes as a `CAEmitterLayer` (#1616): Core Animation moves them in the render server, so the main thread does no work
/// per frame, whether the screen is still or scrolling (LESSONS 49). A pause freezes the layer's clock, and a resume carries on
/// from the frozen instant, so the flakes never jump (`SnowEmission.resumedBeginTime`). Never touched, never read by VoiceOver.
struct SnowEmitterView: UIViewRepresentable {
    /// The flakes' colour (opacity comes from `SnowEmission`).
    let color: UIColor
    /// Flakes stand still (`SnowEmission.isPaused`).
    let paused: Bool

    func makeUIView(context: Context) -> SnowEmitterUIView {
        let view = SnowEmitterUIView()
        view.apply(color: color, paused: paused)
        return view
    }

    func updateUIView(_ view: SnowEmitterUIView, context: Context) {
        view.apply(color: color, paused: paused)
    }
}

/// Hosts the emitter in a sublayer that follows the view's bounds; clips to them, so no flake falls over the bars below the band.
final class SnowEmitterUIView: UIView {
    private let emitter = CAEmitterLayer()
    private var emission: SnowEmission?
    private var color: UIColor = .white
    private var isPaused = false

    /// The one flake image: a white disc, tinted per cell colour, drawn at the screen's scale so it stays sharp.
    private static let flakeImage: CGImage? = {
        let side = SnowEmission.imageDiameter
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        format.scale = 3
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: side, height: side)).fill()
        }
        return image.cgImage
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        clipsToBounds = true
        layer.addSublayer(emitter)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Takes the colour and the pause state the view is given; both are cheap and idempotent, so SwiftUI can call it on every update.
    func apply(color newColor: UIColor, paused: Bool) {
        if newColor != color {
            color = newColor
            // The cell keeps its flakes: only its tint changes.
            if emission != nil { emitter.setValue(tint, forKeyPath: "emitterCells.flake.color") }
        }
        setPaused(paused)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let next = SnowEmission(size: bounds.size)
        guard next != emission else { return }
        let hadFlakes = emission != nil
        emission = next
        // A resize keeps the flakes in the air and only retunes the emitter; a new field would blink (#1616).
        if hadFlakes, let next { retune(for: next) } else { rebuild() }
    }

    /// The emitter's clock, in its own time: stands still while paused. For tests.
    var emitterLocalTime: TimeInterval { emitter.convertTime(CACurrentMediaTime(), from: nil) }

    /// What the emitter is set to now, read back from the layer. For tests.
    var emitterState: EmitterState? {
        guard let cell = emitter.emitterCells?.first else { return nil }
        return EmitterState(velocity: cell.velocity, longitude: cell.emissionLongitude, lifetime: cell.lifetime, frame: emitter.frame)
    }

    /// The emitter's settings as read back from the layer.
    struct EmitterState {
        var velocity: CGFloat
        var longitude: CGFloat
        var lifetime: Float
        var frame: CGRect
    }

    /// A new band size for a running emitter: the frame, the line flakes are born on, and the cell's speeds, set in place.
    private func retune(for emission: SnowEmission) {
        // A standalone layer animates these implicitly: the new band applies at once.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: -SnowEmission.radii.upperBound)
        emitter.emitterSize = CGSize(width: bounds.width, height: 1)
        CATransaction.commit()
        let values: [(String, Any)] = [
            ("lifetime", Float(emission.lifetime)), ("velocity", emission.velocity), ("velocityRange", emission.velocityRange)
        ]
        for (key, value) in values { emitter.setValue(value, forKeyPath: "emitterCells.flake.\(key)") }
    }

    /// The flakes' colour at their mean opacity (each cell differs from it by `alphaRange`).
    private var tint: CGColor { color.withAlphaComponent(SnowEmission.meanOpacity).cgColor }

    /// A new band size: the flakes are laid out again for it and the field is warmed up, so it never starts empty.
    private func rebuild() {
        emitter.removeAllAnimations()
        guard let emission, let flakeImage = Self.flakeImage else {
            emitter.emitterCells = nil
            return
        }
        emitter.frame = bounds
        emitter.emitterShape = .line
        // Just above the band's top edge, as wide as the band: flakes enter from above and fall through.
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: -SnowEmission.radii.upperBound)
        emitter.emitterSize = CGSize(width: bounds.width, height: 1)
        emitter.renderMode = .oldestLast
        emitter.birthRate = 1
        let cell = CAEmitterCell()
        cell.name = "flake"
        cell.contents = flakeImage
        cell.contentsScale = 3
        cell.birthRate = Float(emission.birthRate)
        cell.lifetime = Float(emission.lifetime)
        cell.velocity = emission.velocity
        cell.velocityRange = emission.velocityRange
        cell.emissionLongitude = SnowEmission.emissionLongitude
        cell.emissionRange = SnowEmission.drift
        cell.scale = emission.scale
        cell.scaleRange = emission.scaleRange
        cell.alphaRange = Float(emission.alphaRange)
        cell.color = tint
        emitter.emitterCells = [cell]
        // Warm-up: begin one lifetime ago, so the band is already full of flakes when it first shows.
        emitter.speed = 1
        emitter.timeOffset = 0
        emitter.beginTime = CACurrentMediaTime() - emission.lifetime
        if isPaused { freeze() }
    }

    private func setPaused(_ paused: Bool) {
        guard paused != isPaused else { return }
        isPaused = paused
        if paused { freeze() } else { thaw() }
    }

    /// Core Animation's pause: the layer's clock stops at its own current time.
    private func freeze() {
        guard emitter.speed != 0 else { return }
        let local = emitter.convertTime(CACurrentMediaTime(), from: nil)
        emitter.speed = 0
        emitter.timeOffset = local
    }

    /// Core Animation's resume: the clock carries on from the instant it stopped at, not from where the wall clock now is.
    private func thaw() {
        guard emitter.speed == 0 else { return }
        let pausedAt = emitter.timeOffset
        emitter.timeOffset = 0
        emitter.beginTime = 0
        emitter.speed = 1
        let localNow = emitter.convertTime(CACurrentMediaTime(), from: nil)
        emitter.beginTime = SnowEmission.resumedBeginTime(localNow: localNow, pausedAt: pausedAt)
    }
}
