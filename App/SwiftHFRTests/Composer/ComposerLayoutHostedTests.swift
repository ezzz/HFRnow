import HFRStorage
import SwiftUI
@testable import SwiftHFR
import Testing
import UIKit

@MainActor
private final class ProbeBox {
    var frames: [ComposerLayoutProbe.Part: CGRect] = [:]
    /// The hosting window's usable horizontal range: the screen's width less its side safe-area insets (the iPhone Duo cover
    /// screen keeps 84 pt on its trailing side for the system bars), whatever the device (#1084).
    var leadingEdge: CGFloat = 0
    /// The hosting window's top safe-area inset: under it, where the full-screen composers' buttons sit (#1137).
    var topInset: CGFloat = 0
    /// The hosting window's height.
    var height: CGFloat = 0
    var trailingEdge: CGFloat = 0
    var midX: CGFloat { (leadingEdge + trailingEdge) / 2 }

    var probe: ComposerLayoutProbe {
        ComposerLayoutProbe(frame: { [weak self] part, frame in self?.frames[part] = frame })
    }
}

/// The real reply composer hosted in a window the size of the screen (402 × 874 pt on an iPhone 18 Pro), its parts' frames
/// read through `ComposerLayoutProbe` (#854). The composer is legacy's: the bar above the card, the controls under it.
@MainActor
@Suite(.serialized)
struct ComposerLayoutHostedTests {
    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    private func host(
        size: DynamicTypeSize, text: String, model: ReplyComposerModel = ComposerFixture.model(poster: ScriptedPoster([])),
        placement: ComposerPlacement = .sheet
    ) async throws -> ProbeBox {
        let box = ProbeBox()
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let view = ReplyComposerView(model: model, placement: placement) { _ in }
            .environment(\.dynamicTypeSize, size)
            .environment(\.composerLayoutProbe, box.probe)
            .appTypography(TextScale(percent: 100), density: .regular)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.effectiveGeometry.coordinateSpace.bounds
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        defer { window.isHidden = true }
        window.layoutIfNeeded()
        box.leadingEdge = window.safeAreaInsets.left
        box.topInset = window.safeAreaInsets.top
        box.height = window.bounds.height
        box.trailingEdge = window.bounds.width - window.safeAreaInsets.right
        // Polls until the draft is read, then until the text is laid out (a cold simulator can take a while).
        await until(every: .milliseconds(50)) { model.canEdit }
        model.update(text: text)
        // Then until the frames stop moving (four equal reads in a row): the state the tests measure, not a fixed delay.
        var last: [ComposerLayoutProbe.Part: CGRect] = [:]
        var steady = 0
        await until(every: .milliseconds(50)) {
            window.layoutIfNeeded()
            let ready = box.frames[.controls] != nil && box.frames[.card] != nil
            steady = ready && box.frames == last ? steady + 1 : 0
            last = box.frames
            return steady >= 4
        }
        // The wait also ends at its deadline: without this the tests would measure a frame still moving (#1119).
        try #require(steady >= 4, "frames never settled: \(box.frames)")
        return box
    }

    /// The control row sits under the text card, never inside it.
    @Test(arguments: [DynamicTypeSize.large, .xLarge])
    func theControlRowSitsUnderTheCard(size: DynamicTypeSize) async throws {
        let box = try await host(size: size, text: "Bonjour")
        let card = try #require(box.frames[.card])
        let controls = try #require(box.frames[.controls])
        #expect(controls.minY >= card.maxY - 0.5, "card \(card), controls \(controls)")
    }

    /// #1126 (delta review): at every text size the three buttons' drawn circles stay inside the screen's edges and apart, in the
    /// legacy's bar. The circles are probed, not their hit areas: a hit area is never wider than its slot, the circle drawn inside
    /// it can be.
    @Test(arguments: [DynamicTypeSize.accessibility5, .accessibility3, .large])
    func theThreeCirclesFitBetweenTheScreensEdges(size: DynamicTypeSize) async throws {
        guard isPhone else { return }
        let box = try await host(size: size, text: "Bonjour")
        let close = try #require(box.frames[.closeCircle])
        let drafts = try #require(box.frames[.draftsCircle])
        let send = try #require(box.frames[.sendCircle])
        for (part, circle) in [("close", close), ("drafts", drafts), ("send", send)] {
            #expect(circle.minX >= box.leadingEdge - 0.5, "\(part) clipped on the left: \(circle)")
            #expect(circle.maxX <= box.trailingEdge + 0.5, "\(part) clipped on the right: \(circle)")
            #expect(abs(circle.width - circle.height) < 0.5, "\(part) is a circle: \(circle)")
        }
        #expect(close.maxX <= drafts.minX + 0.5, "close \(close), drafts \(drafts)")
        #expect(drafts.maxX <= send.minX + 0.5, "drafts \(drafts), send \(send)")
    }

    /// #1137: a new private message and a new topic fill the screen, and their glass buttons sit in the top band, just under the
    /// safe area, fully visible, above the recipient and subject fields.
    @Test(arguments: [true, false])
    func aNewMessageOrATopicOpensFullWithItsButtonsInTheTopBand(isNewTopic: Bool) async throws {
        guard isPhone else { return }
        let target: ComposerTarget = isNewTopic ? .newTopic(newTopicTarget) : .newPrivateMessage(newMessageTarget)
        let model = ReplyComposerModel(
            composing: target, services: ComposerFixture.services(poster: ScriptedPoster([])), autosaveDelay: .seconds(60)
        )
        let box = try await host(size: .large, text: "Bonjour", model: model)
        let card = try #require(box.frames[.card])
        let fields = try #require(box.frames[.fields])
        #expect(card.maxY > box.height / 2, "the card fills the screen: \(card), window \(box.height)")
        for part in [ComposerLayoutProbe.Part.closeCircle, .draftsCircle, .sendCircle] {
            guard let circle = box.frames[part] else {
                // A new composer has no drafts button (LOT-101: only a topic's reply archives drafts).
                #expect(part == .draftsCircle, "\(part) is missing")
                continue
            }
            #expect(circle.minY >= box.topInset - 0.5, "\(part) under the safe area: \(circle), inset \(box.topInset)")
            #expect(circle.maxY <= box.topInset + 100, "\(part) in the top band: \(circle)")
            #expect(circle.maxY <= fields.minY + 0.5, "\(part) above the fields: \(circle), fields \(fields)")
            #expect(circle.minX >= box.leadingEdge - 0.5 && circle.maxX <= box.trailingEdge + 0.5, "\(part) fully visible: \(circle)")
        }
    }
}
