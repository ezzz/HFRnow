@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// The presenter left to the app's rule (no forced placement): the reader's composer is legacy's full-screen cover on an iPhone
/// (`MessagesView.swift:5429-5443` @ 87fe0d1c), a sheet on an iPad.
@MainActor
@Suite(.serialized)
struct ComposerPlacementSwitchHostedTests {
    @Test func theReaderShowsLegacysPresentation() async throws {
        let state = SwitchState(ComposerFixture.model(poster: ScriptedPoster([])))
        let host = UIHostingController(rootView: SwitchHost(state: state))
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        await until { host.presentedViewController != nil }
        let presented = try #require(host.presentedViewController, "presented")
        let isPhone = UIDevice.current.userInterfaceIdiom == .phone
        #expect(presented.modalPresentationStyle.coversTheScreen == isPhone, "\(presented.modalPresentationStyle.rawValue)")
    }
}

@MainActor
@Observable
private final class SwitchState {
    var composer: ReplyComposerModel?
    init(_ composer: ReplyComposerModel?) { self.composer = composer }
}

/// The reader's presenter with no forced placement.
private struct SwitchHost: View {
    @Bindable var state: SwitchState

    var body: some View {
        Color.gray.modifier(ReaderComposerPresenter(composer: $state.composer) { _, _ in })
    }
}

extension UIModalPresentationStyle {
    /// A full-screen cover: UIKit's `.fullScreen` (legacy's `coverVerticalFullScreen`, `MessagesView.swift:6019-6120` @ 87fe0d1c)
    /// or `.overFullScreen`, which SwiftUI's `fullScreenCover` uses (measured on the iOS 27.0 simulator, CI run of #985; the iOS 26
    /// style is not measured, Mac check pending, #1688). Either one covers the whole screen; a sheet (`.pageSheet`, `.formSheet`) does not.
    var coversTheScreen: Bool { self == .fullScreen || self == .overFullScreen }
}
