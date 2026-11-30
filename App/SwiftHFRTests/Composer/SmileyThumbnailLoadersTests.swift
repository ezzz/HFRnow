import Foundation
import HFRNetwork
@testable import SwiftHFR
import Testing

/// #1256: the smiley and GIF pickers share one image loader per source; a grid of thumbnails builds no loader, fetcher or
/// transport per cell, and never reaches the network except through the (counting) transport it is given.
struct SmileyThumbnailLoadersTests {
    /// A loopback transport that answers a non-image body after a pause, so concurrent cells overlap.
    private func transport() -> MockTransport {
        MockTransport { request async throws(NetworkError) -> HTTPResponse in
            try? await Task.sleep(for: .milliseconds(50))
            return HTTPResponse(statusCode: 200, url: request.url, body: Data("not an image".utf8))
        }
    }

    /// Every cell of a source gets the same loader, on the same transport: no per-cell fetcher or URL session.
    @Test func cellsShareOneLoaderPerSource() {
        let loaders = SmileyThumbnailLoaders.live
        let first = loaders.loader(for: .smiley).fetcher.transport as AnyObject
        let second = SmileyThumbnailLoaders.live.loader(for: .smiley).fetcher.transport as AnyObject
        let gif = loaders.loader(for: .gif).fetcher.transport as AnyObject
        #expect(first === second)
        #expect(first === gif)
        #expect(first === ReaderImageFetcher.sharedTransport as AnyObject)
    }

    /// The host rules stay per source: smileys never leave the forum host, the GIF panel only Giphy's CDN.
    @Test func eachSourceKeepsItsHostRules() {
        let loaders = SmileyThumbnailLoaders.live
        #expect(!loaders.smiley.allowsThirdParty)
        #expect(loaders.smiley.hostFilter == nil)
        #expect(loaders.gif.allowsThirdParty)
        let filter = loaders.gif.hostFilter
        #expect(filter?(URL(string: "https://media.giphy.com/media/x/giphy.gif")!) == true)
        #expect(filter?(URL(string: "https://other.example/x.gif")!) == false)
    }

    /// A GIF thumbnail on another host sends no request through the shared GIF loader.
    @Test func theGifLoaderRefusesAnOffHostThumbnail() async throws {
        let transport = transport()
        let loaders = SmileyThumbnailLoaders(fetcher: ReaderImageFetcher(transport: transport))
        _ = await loaders.loader(for: .gif).image(at: try #require(URL(string: "https://other.example/x.gif")))
        #expect(await transport.requests.isEmpty)
    }

    /// 30 cells showing the same smiley at once cost one GET through the shared loader and the coalescing transport.
    @Test func thirtyCellsOfOneSmileyCostOneRequest() async throws {
        let transport = transport()
        let loaders = SmileyThumbnailLoaders(fetcher: ReaderImageFetcher(transport: CoalescingTransport(base: transport)))
        let url = try #require(URL(string: "https://img.example/smileys/shared-\(UUID().uuidString).gif"))
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<30 {
                group.addTask { _ = await loaders.loader(for: .smiley).image(at: url) }
            }
        }
        #expect(await transport.requests.count == 1)
    }
}
