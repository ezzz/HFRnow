import Foundation
import SwiftUI
@testable import SwiftHFR
import Testing
import UIKit

/// Where the reader shows its composers: legacy's full-screen cover on an iPhone (`MessagesView.swift:5429-5443` @ 87fe0d1c, #855),
/// a sheet on an iPad; the presenter watches the close once whichever it shows.
@MainActor
@Suite(.serialized)
struct ComposerPlacementTests {
    @Test(arguments: [true, false])
    func theReaderShowsLegacysCoverOnAnIPhoneAndASheetOnAnIPad(isPhone: Bool) {
        #expect(ComposerPlacement.reader(isPhone: isPhone) == (isPhone ? .cover : .sheet))
    }

    /// The presenter watches the close for its sheet too: `onClose` once, the binding cleared, the sheet dismissed.
    @Test func aSheetComposerClosesOnceThroughItsPresenter() async throws {
        let composer = ComposerFixture.model(poster: ScriptedPoster([]))
        let state = PresentedComposer(composer)
        state.placement = .sheet
        let host = UIHostingController(rootView: PresentedHost(state: state))
        let window = try #require(Self.window(host))
        defer { window.isHidden = true }
        await Self.waitUntil { host.presentedViewController != nil }
        await composer.start()
        await composer.requestClose()
        await Self.waitUntil { state.composer == nil && host.presentedViewController == nil }
        #expect(await state.probe.settled(), "an update after the change was rendered")
        #expect(state.closes.count == 1, "\(state.closes)")
        #expect(state.composer == nil)
        #expect(host.presentedViewController == nil)
    }

    /// Legacy's cover (#855): the presenter shows the composer full screen (`coversTheScreen`, as legacy's
    /// `coverVerticalFullScreen`), watches its close once and dismisses it.
    @Test func aCoverComposerIsFullScreenAndClosesOnceThroughItsPresenter() async throws {
        let composer = ComposerFixture.model(poster: ScriptedPoster([]))
        let state = PresentedComposer(composer)
        state.placement = .cover
        let host = UIHostingController(rootView: PresentedHost(state: state))
        let window = try #require(Self.window(host))
        defer { window.isHidden = true }
        await Self.waitUntil { host.presentedViewController.map { Self.textView(in: $0.view) != nil } ?? false }
        let presented = try #require(host.presentedViewController)
        #expect(presented.modalPresentationStyle.coversTheScreen, "\(presented.modalPresentationStyle.rawValue)")
        #expect(Self.textView(in: host.view) == nil, "the editor is in the cover, not over the page")
        await composer.start()
        await composer.requestClose()
        await Self.waitUntil { state.composer == nil && host.presentedViewController == nil }
        #expect(await state.probe.settled(), "an update after the change was rendered")
        #expect(state.closes.count == 1, "\(state.closes)")
        #expect(host.presentedViewController == nil)
    }

    private static func window(_ host: UIViewController) -> UIWindow? {
        guard let scene = UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene else {
            return nil
        }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = host
        window.isHidden = false
        host.view.layoutIfNeeded()
        return window
    }

    private static func waitUntil(_ condition: () -> Bool) async {
        await SwiftHFRTests.until(condition)
    }

    private static func textView(in view: UIView) -> UITextView? {
        if let found = view as? UITextView { return found }
        for child in view.subviews { if let found = textView(in: child) { return found } }
        return nil
    }
}

@MainActor
@Observable
private final class PresentedComposer {
    var composer: ReplyComposerModel?
    var closes: [ReplyComposerModel.CloseReason] = []
    var placement = ComposerPlacement.sheet
    let probe = RenderProbe()
    init(_ composer: ReplyComposerModel?) { self.composer = composer }
}

/// The reader's presenter over a stand-in page.
private struct PresentedHost: View {
    @Bindable var state: PresentedComposer

    var body: some View {
        Color.gray.modifier(ReaderComposerPresenter(composer: $state.composer, placement: state.placement) { _, reason in
            state.closes.append(reason)
        })
        .background { RenderProbeView(probe: state.probe) }
    }
}
