import Foundation
@testable import HFRNetwork
@testable import SwiftHFR
import Testing

/// #1256: the smiley and GIF pickers share one image loader per source; a grid of thumbnails builds no loader, fetcher or
/// transport per cell, and reaches the network only through the (counting, loopback) transport it is given.
@MainActor
struct SmileyThumbnailLoadersTests {
    private static let smileyBase = "https://forum-images.hardware.fr/icones/smilies/"
    private static let gifBase = "https://media.giphy.com/media/x/"

    /// A loopback transport that answers a non-image body after a pause, so concurrent cells overlap.
    private func transport() -> MockTransport {
        MockTransport { request async throws(NetworkError) -> HTTPResponse in
            try? await Task.sleep(for: .milliseconds(50))
            return HTTPResponse(statusCode: 200, url: request.url, body: Data("not an image".utf8))
        }
    }

    /// Holds every request until `release()`, so the cells' loads overlap without relying on a delay.
    private actor Gate {
        private var open = false
        private var waiters: [CheckedContinuation<Void, Never>] = []
        func wait() async { if !open { await withCheckedContinuation { waiters.append($0) } } }
        func release() { open = true; waiters.forEach { $0.resume() }; waiters = [] }
    }

    private func loaders(_ transport: MockTransport) -> SmileyThumbnailLoaders {
        SmileyThumbnailLoaders(fetcher: ReaderImageFetcher(transport: CoalescingTransport(base: transport)))
    }

    /// The app's loaders sit on the one app-wide cookie-less transport, for both sources.
    @Test func theLiveLoadersShareTheAppTransport() {
        let live = SmileyThumbnailLoaders.live
        let shared = ReaderImageFetcher.sharedTransport as AnyObject
        #expect(live.loader(for: .smiley).fetcher.transport as AnyObject === shared)
        #expect(live.loader(for: .gif).fetcher.transport as AnyObject === shared)
    }

    /// The host rules stay per source, read through what a cell uses: smileys on the forum host only, GIFs on Giphy only.
    @Test func eachSourceKeepsItsHostRules() throws {
        let live = SmileyThumbnailLoaders.live
        let smiley = live.loader(for: .smiley)
        #expect(!smiley.allowsThirdParty)
        #expect(smiley.hostFilter == nil)
        let gif = live.loader(for: .gif)
        #expect(gif.allowsThirdParty)
        #expect(gif.hostFilter?(try #require(URL(string: Self.gifBase + "a.gif"))) == true)
        #expect(gif.hostFilter?(try #require(URL(string: "https://other.example/x.gif"))) == false)
    }

    /// 30 cells of each source, built by the view itself, all load through the injected loaders: one GET per distinct URL, none
    /// through another transport (a loader built per cell would bypass the counting one).
    @Test func cellsOfASourceLoadThroughTheSharedLoader() async throws {
        let transport = transport()
        let shared = loaders(transport)
        let urls = try (0..<30).map { try #require(URL(string: Self.smileyBase + "s\($0).gif")) }
        let coordinators = urls.map { _ in SmileyThumbnailView(url: urls[0], loaders: shared).makeCoordinator() }
        await withTaskGroup(of: Void.self) { group in
            for (coordinator, url) in zip(coordinators, urls) {
                let loader = coordinator.loader
                group.addTask { _ = await loader.image(at: url) }
            }
        }
        #expect(await transport.requests.count == 30)
        #expect(Set(await transport.requests.map(\.url)).count == 30)
    }

    /// 30 cells showing the same smiley at once cost one GET: the shared loader sits on the coalescing transport. The base is held
    /// on a gate until every cell has joined the exchange in flight (a condition, not a delay: `CoalescingTransportTests`).
    @Test func thirtyCellsOfOneSmileyCostOneRequest() async throws {
        let gate = Gate()
        let transport = MockTransport { request async throws(NetworkError) -> HTTPResponse in
            await gate.wait()
            return HTTPResponse(statusCode: 200, url: request.url, body: Data("not an image".utf8))
        }
        let coalescing = CoalescingTransport(base: transport)
        let shared = SmileyThumbnailLoaders(fetcher: ReaderImageFetcher(transport: coalescing))
        let url = try #require(URL(string: Self.smileyBase + "same-\(UUID().uuidString).gif"))
        let coordinators = (0..<30).map { _ in SmileyThumbnailView(url: url, loaders: shared).makeCoordinator() }
        await withTaskGroup(of: Void.self) { group in
            for coordinator in coordinators {
                let loader = coordinator.loader
                group.addTask { _ = await loader.image(at: url) }
            }
            while coalescing.waitingCallers < 30 { await Task.yield() }
            await gate.release()
        }
        #expect(await transport.requests.count == 1)
    }

    /// The GIF cells use the GIF rules: an off-host thumbnail sends nothing, a Giphy one is asked.
    @Test func gifCellsUseTheGifRules() async throws {
        let transport = transport()
        let shared = loaders(transport)
        let off = try #require(URL(string: "https://other.example/x.gif"))
        let giphy = try #require(URL(string: Self.gifBase + "b.gif"))
        let cell = SmileyThumbnailView(url: off, source: .gif, loaders: shared).makeCoordinator()
        _ = await cell.loader.image(at: off)
        #expect(await transport.requests.isEmpty)
        _ = await cell.loader.image(at: giphy)
        #expect(await transport.requests.map(\.url.host) == ["media.giphy.com"])
    }
}
