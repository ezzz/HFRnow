import Foundation
import HFRNetwork
@testable import SwiftHFR
import Testing
import WebKit

/// #678: the viewer opens an SVG, as legacy (`isSVG` and `display(svgData:)`, `MessagesView.swift:6788-6801, 7075-7120` @ 87fe0d1c),
/// and nothing in the file runs, loads or navigates.
struct ViewerSVGTests {
    private func isSVG(_ text: String, _ mimeType: String = "image/png") -> Bool {
        ViewerSVG.isSVG(data: Data(text.utf8), mimeType: mimeType)
    }

    @Test func theMIMETypeAloneIsEnough() {
        #expect(isSVG("anything", "image/svg+xml") && isSVG("", "Image/SVG+XML"))
        #expect(!isSVG("anything", "image/png"))
    }

    @Test(arguments: [
        "<svg xmlns=\"http://www.w3.org/2000/svg\">", "<svg/>", "<svg>", "\n  <SVG width=\"1\">", "\u{FEFF}<svg>",
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<svg>"
    ])
    func theFirstBytesAreEnoughWhateverTheType(start: String) {
        #expect(isSVG(start), "\(start)")
    }

    @Test(arguments: ["<svgx>", "<html><svg></svg></html>", "text <svg>", "", "<?xml version=\"1.0\"?><html/>"])
    func anythingElseIsNoSVG(start: String) {
        #expect(!isSVG(start), "\(start)")
    }

    @Test func aBitmapIsNoSVG() {
        #expect(!ViewerImage(data: readerTestPixel, mimeType: "image/png").isSVG)
    }

    @Test func aCharacterCutAtTheEndOfTheReadBytesDoesNotHideTheSVG() {
        let head = "<svg>"
        #expect(isSVG(head + String(repeating: "a", count: 4095 - head.utf8.count) + "é"))
    }

    /// The file cannot leave its `src`: it is base64, and the policy allows no source but that one.
    @Test func thePageHoldsTheFileAsBase64UnderAPolicyThatLoadsNothing() {
        let hostile = "<svg/>\"><script src=\"https://example.com/a.js\"></script>"
        let page = ViewerSVG.page(for: Data(hostile.utf8))
        #expect(!page.contains("<script") && !page.contains("example.com"))
        #expect(page.contains("src=\"data:image/svg+xml;base64,\(Data(hostile.utf8).base64EncodedString())\""))
        #expect(page.contains("content=\"\(ViewerSVG.contentSecurityPolicy)\""))
        #expect(ViewerSVG.contentSecurityPolicy.hasPrefix("default-src 'none'; img-src data:; "))
        #expect(!ViewerSVG.contentSecurityPolicy.contains("http") && !ViewerSVG.contentSecurityPolicy.contains("script-src"))
        #expect(page.contains("maximum-scale=7.5"))
    }

    @Test @MainActor func theWebViewRunsNoScriptAndKeepsNothing() {
        let configuration = ViewerSVG.makeConfiguration()
        #expect(!configuration.defaultWebpagePreferences.allowsContentJavaScript)
        #expect(!configuration.websiteDataStore.isPersistent)
    }

    // MARK: Download

    private func transport(_ body: Data, _ mimeType: String) -> MockTransport {
        MockTransport { request in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": mimeType], url: request.url, body: body)
        }
    }

    @Test(arguments: ["image/svg+xml; charset=utf-8", "image/png"])
    func anSVGIsDownloadedThroughTheViewersOwnClient(contentType: String) async throws {
        let body = Data("<svg xmlns=\"http://www.w3.org/2000/svg\"/>".utf8)
        let transport = transport(body, contentType)
        let services = ImageViewerServices.live(fetcher: ReaderImageFetcher(transport: transport))
        let image = try await services.load(url("https://example.com/logo.svg"), true)
        #expect(image.isSVG && image.data == body)
        #expect(await transport.requests.count == 1)
    }

    /// Policy C decides before any request, for an SVG as for any picture.
    @Test func aThirdPartySVGWithoutConsentIsNotRequested() async throws {
        let transport = transport(Data("<svg/>".utf8), "image/svg+xml")
        let services = ImageViewerServices.live(fetcher: ReaderImageFetcher(transport: transport))
        await #expect(throws: ReaderImageFetcher.Failure.refused) {
            _ = try await services.load(url("https://example.com/logo.svg"), false)
        }
        #expect(await transport.requests.isEmpty)
    }
}

/// The same page in a real web view.
@MainActor
@Suite(.serialized)
struct ViewerSVGWebTests: ReaderWebTesting {
    /// Green; its script and its handler would paint it red.
    private static let hostile = Data("""
        <svg xmlns="http://www.w3.org/2000/svg" width="10" height="10" \
        onload="document.getElementById('r').setAttribute('fill', '#ff0000')">
        <rect id="r" width="10" height="10" fill="#00ff00"/>
        <script>document.getElementById('r').setAttribute('fill', '#ff0000');</script></svg>
        """.utf8)

    /// The colour of the image's centre, as WebKit draws it: `r,g,b`.
    private func colour(in view: WKWebView) async throws -> String? {
        let script = """
            const image = document.images[0]; await image.decode();
            const canvas = document.createElement('canvas'); canvas.width = 10; canvas.height = 10;
            const context = canvas.getContext('2d'); context.drawImage(image, 0, 0, 10, 10);
            return Array.from(context.getImageData(5, 5, 1, 1).data).slice(0, 3).join(',');
            """
        return try await answer(of: "the SVG page", within: .seconds(120)) {
            try await view.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .defaultClient)
        } as? String
    }

    @Test func theSVGIsDrawnAndItsScriptNeverRuns() async throws {
        let view = ViewerSVGWebView()
        var failures = 0
        view.onFailure = { failures += 1 }
        let window = hostInWindow(view)
        view.show(Self.hostile)
        try #require(await until { view.isLoaded || failures > 0 })
        #expect(failures == 0)
        #expect(try await colour(in: view) == "0,255,0")
        withExtendedLifetime(window) {}
    }

    /// Only the page's own load is allowed: another one is refused, and the picture stays, with no failure reported.
    @Test func noOtherNavigationIsFollowed() async throws {
        let view = ViewerSVGWebView()
        var failures = 0
        view.onFailure = { failures += 1 }
        let window = hostInWindow(view)
        view.show(Self.hostile)
        try #require(await until { view.isLoaded || failures > 0 })
        view.loadHTMLString("<p id=\"other\">autre page</p>", baseURL: nil)
        // A round trip through the page's process, after the refused load.
        #expect(try await colour(in: view) == "0,255,0")
        let other = try await answer(of: "the SVG page", within: .seconds(120)) {
            try await view.evaluateJavaScript("document.getElementById('other') === null")
        }
        #expect(other as? Bool == true)
        #expect(failures == 0)
        withExtendedLifetime(window) {}
    }
}
