import HFRModels
import HFRNetwork
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit
import WebKit

/// #1242: a root swap (a Duo fold, an iPad resize across regular width) hands the same `TopicReaderModel` to a new
/// `TopicReaderView`, and the old view goes away without reporting what it had open. The real view, in a window: showing it
/// frees what the old one held, so the page is not left ignoring its taps.
@MainActor
@Suite(.serialized)
struct ReaderRootSwapComposerTests: ReaderWebTesting {
    /// Changing `generation` replaces the reader view, as a root swap does: same model, new view state.
    @Observable
    @MainActor
    final class Swap {
        var generation = 0
    }

    private struct Root: View {
        let swap: Swap
        let reader: TopicReaderModel
        let services: ReaderServices
        let composer: ComposerServices

        var body: some View {
            NavigationStack {
                TopicReaderView(model: reader, services: services, composer: composer).id(swap.generation)
            }
        }
    }

    private struct Hosted {
        let window: UIWindow
        let host: UIViewController
        let swap: Swap
    }

    /// A reader whose page offers a reply, loaded before any view shows it.
    private func loadedReader() async throws -> TopicReaderModel {
        let pages = FakeTopicPages { target in
            var page = readerPage(page: target.page)
            page.answerURL = replyFormURL
            return page
        }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic), page: 1), title: "Sujet", source: pages)
        await reader.onAppear()
        try #require(reader.replyTarget != nil)
        return reader
    }

    private func host(_ reader: TopicReaderModel) throws -> Hosted {
        let services = ReaderServices(
            imageFetcher: ReaderImageFetcher(transport: MockTransport(replies: [])),
            settings: ReaderSettings(
                autoLoadsThirdPartyImages: { false }, renderOptions: { ReaderRenderOptions() }, swipesPages: { false }
            ),
            profiles: FakeUserProfiles([])
        )
        let swap = Swap()
        let root = Root(swap: swap, reader: reader, services: services, composer: ComposerFixture.services(poster: ScriptedPoster([])))
        let host = UIHostingController(rootView: root)
        let scene = try #require(UIApplication.shared.connectedScenes.first(where: { $0 is UIWindowScene }) as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = host
        window.isHidden = false
        window.layoutIfNeeded()
        return Hosted(window: window, host: host, swap: swap)
    }

    private func webViews(in view: UIView) -> [WKWebView] {
        if let web = view as? WKWebView { return [web] }
        return view.subviews.flatMap { webViews(in: $0) }
    }

    private func webController(in hosted: Hosted) -> ReaderWebController? {
        webViews(in: hosted.host.view).last?.navigationDelegate as? ReaderWebController
    }

    /// A few frames, for what a change would still start.
    private func pause() async throws {
        try await Task.sleep(for: .milliseconds(500))
    }

    @Test(.timeLimit(.minutes(2)), arguments: [ReaderComposer.reply, .edit, .privateMessage])
    func aNewViewFreesTheSlotAStaleComposerHeld(stale: ReaderComposer) async throws {
        let reader = try await loadedReader()
        reader.composer(stale, isOpen: true)
        try #require(!reader.composerSlotIsFree)

        let hosted = try host(reader)
        defer { hosted.window.isHidden = true }
        #expect(await until({ reader.composerSlotIsFree }, timeout: .seconds(30)), "still held: \(reader.openComposers)")
        // The new web view takes the page's taps again.
        #expect(await until({ webController(in: hosted)?.ignoresPageTaps == false }, timeout: .seconds(30)))
        try await pause()
        #expect(reader.openComposers.isEmpty)
        #expect(webController(in: hosted)?.ignoresPageTaps == false)
    }

    @Test(.timeLimit(.minutes(2)), arguments: [ReaderCover.sheet, .poll])
    func aNewViewForgetsAStaleCover(stale: ReaderCover) async throws {
        let reader = try await loadedReader()
        reader.cover(stale, isOpen: true)

        let hosted = try host(reader)
        defer { hosted.window.isHidden = true }
        #expect(await until({ reader.covers.isEmpty }, timeout: .seconds(30)), "still covered: \(reader.covers)")
    }

    /// A reply handed over while no view watched: the new view opens its composer instead of leaving the slot held.
    @Test(.timeLimit(.minutes(2)))
    func aNewViewTakesAReplyNoViewHadTaken() async throws {
        let reader = try await loadedReader()
        await reader.requestReply()
        try #require(reader.pendingReply != nil && !reader.composerSlotIsFree)

        let hosted = try host(reader)
        defer { hosted.window.isHidden = true }
        #expect(
            await until({ reader.pendingReply == nil && hosted.host.presentedViewController != nil }, timeout: .seconds(30)),
            "pending \(String(describing: reader.pendingReply))"
        )
        try await pause()
        #expect(reader.openComposers == [.reply], "the open composer must be reported: \(reader.openComposers)")
    }

    /// A reply composer on screen, then the reader view replaced: the cover goes with the old view, and nothing it reports
    /// afterwards takes the slot back. `.id` replaces the reader inside a `NavigationStack` that stays; a real root swap
    /// replaces the tab or split root around it too, which this test does not do.
    @Test(.timeLimit(.minutes(2)))
    func replacingTheViewUnderAnOpenReplyFreesTheReader() async throws {
        let reader = try await loadedReader()
        let hosted = try host(reader)
        defer { hosted.window.isHidden = true }
        #expect(await until({ webController(in: hosted) != nil }, timeout: .seconds(30)))
        let oldController = try #require(webController(in: hosted))

        await reader.requestReply()
        #expect(
            await until({ reader.openComposers == [.reply] && hosted.host.presentedViewController != nil }, timeout: .seconds(30))
        )
        #expect(await until({ oldController.ignoresPageTaps }, timeout: .seconds(30)))
        // Not in the middle of the cover's opening: UIKit may refuse a dismissal asked for during a presentation.
        #expect(await until({ hosted.host.presentedViewController?.isBeingPresented == false }, timeout: .seconds(30)))

        hosted.swap.generation += 1
        #expect(
            await until({ reader.composerSlotIsFree && hosted.host.presentedViewController == nil }, timeout: .seconds(30)),
            "held: \(reader.openComposers), presented: \(String(describing: hosted.host.presentedViewController))"
        )
        #expect(await until({
            guard let new = webController(in: hosted) else { return false }
            return new !== oldController && !new.ignoresPageTaps
        }, timeout: .seconds(30)))
        try await pause()
        #expect(reader.openComposers.isEmpty)
        #expect(reader.pendingReply == nil)
    }
}
