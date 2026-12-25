import Foundation
import HFRNetwork
@testable import SwiftHFR
import Testing
import UIKit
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

/// The same page in a real web view. WebKit runs no script of an `<img>`'s SVG by itself, so a hostile file in the finished page proves
/// nothing about the guards around it: each guard is tested alone, on the same SVG put in the page as markup, where its script does run
/// when nothing stops it (`theProbeRunsWithoutAGuard`).
@MainActor
@Suite(.serialized)
struct ViewerSVGWebTests: ReaderWebTesting {
    /// Green. Its handler and its script mark the document they run in.
    private static let hostile = """
        <svg xmlns="http://www.w3.org/2000/svg" width="10" height="10" \
        onload="document.documentElement.setAttribute('data-handler', 'ran')">\
        <rect width="10" height="10" fill="#00ff00"/>\
        <script>document.documentElement.setAttribute('data-script', 'ran');</script></svg>
        """

    /// The viewer's page with the hostile SVG as markup too; `keepsPolicy` false takes the policy out.
    private static func exposedPage(keepsPolicy: Bool) throws -> String {
        let page = ViewerSVG.page(for: Data(hostile.utf8))
        let exposed = page.replacing("</body>", with: hostile + "</body>")
        try #require(exposed != page)
        guard !keepsPolicy else { return exposed }
        let open = exposed.replacing("content=\"\(ViewerSVG.contentSecurityPolicy)\"", with: "content=\"\"")
        try #require(open != exposed)
        return open
    }

    /// What ran in `html` under `configuration`: `handler`, `script`, both, or nothing.
    private func whatRan(in html: String, _ configuration: WKWebViewConfiguration) async throws -> [String] {
        let view = WKWebView(frame: .zero, configuration: configuration)
        let window = hostInWindow(view)
        let waiter = LoadEnd()
        view.navigationDelegate = waiter
        view.loadHTMLString(html, baseURL: nil)
        try #require(await until { waiter.hasFinished || waiter.hasFailed })
        // A page that did not load runs nothing either.
        try #require(waiter.hasFinished && !waiter.hasFailed)
        let script = """
            return ['handler', 'script'].filter((name) => document.documentElement.getAttribute('data-' + name) === 'ran').join(',');
            """
        let ran = try await value(of: script, in: view) as? String
        withExtendedLifetime(window) {}
        return try #require(ran).split(separator: ",").map(String.init)
    }

    private func value(of script: String, in view: WKWebView) async throws -> Any? {
        try await answer(of: "the SVG page", within: .seconds(120)) {
            try await view.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .defaultClient)
        }
    }

    /// The colour of the image's centre, as WebKit draws it: `r,g,b`.
    private func colour(in view: WKWebView) async throws -> String? {
        let script = """
            const image = document.images[0]; await image.decode();
            const canvas = document.createElement('canvas'); canvas.width = 10; canvas.height = 10;
            const context = canvas.getContext('2d'); context.drawImage(image, 0, 0, 10, 10);
            return Array.from(context.getImageData(5, 5, 1, 1).data).slice(0, 3).join(',');
            """
        return try await value(of: script, in: view) as? String
    }

    private func shownView() async throws -> (ViewerSVGWebView, UIWindow?) {
        let view = ViewerSVGWebView()
        var failures = 0
        view.onFailure = { failures += 1 }
        let window = hostInWindow(view)
        view.show(Data(Self.hostile.utf8))
        try #require(await until { view.isLoaded || failures > 0 })
        #expect(failures == 0)
        return (view, window)
    }

    /// The control of the two tests below: with JavaScript on and no policy, the same markup runs both.
    @Test func theProbeRunsWithoutAGuard() async throws {
        let ran = try await whatRan(in: try Self.exposedPage(keepsPolicy: false), WKWebViewConfiguration())
        #expect(ran == ["handler", "script"])
    }

    /// `allowsContentJavaScript = false`, without the policy. Fails if `makeConfiguration` lets the page run JavaScript.
    @Test func theConfigurationAloneStopsAScript() async throws {
        let ran = try await whatRan(in: try Self.exposedPage(keepsPolicy: false), ViewerSVG.makeConfiguration())
        #expect(ran.isEmpty, "ran: \(ran)")
    }

    /// The Content Security Policy, with JavaScript on. Fails if the policy allows inline script.
    @Test func thePolicyAloneStopsAScript() async throws {
        let ran = try await whatRan(in: try Self.exposedPage(keepsPolicy: true), WKWebViewConfiguration())
        #expect(ran.isEmpty, "ran: \(ran)")
    }

    /// The third guard: the file is an `<img>`, drawn, and none of its elements is in the page.
    @Test func theSVGIsDrawnAsAnImageNeverAsMarkup() async throws {
        let (view, window) = try await shownView()
        #expect(try await colour(in: view) == "0,255,0")
        let markup = try await value(of: "return document.querySelectorAll('svg, script, rect, iframe, object, embed').length;", in: view)
        #expect((markup as? NSNumber)?.intValue == 0)
        withExtendedLifetime(window) {}
    }

    /// Only the page's own load is allowed. The test waits for the view's decision on the other one, or for that one to finish: an
    /// allowed navigation is a second finished load, never a race.
    @Test func noOtherNavigationIsFollowed() async throws {
        let (view, window) = try await shownView()
        view.loadHTMLString("<p id=\"other\">autre page</p>", baseURL: nil)
        try #require(await until { view.refusedNavigations > 0 || view.finishedLoads > 1 })
        #expect(view.refusedNavigations == 1)
        #expect(view.finishedLoads == 1)
        #expect(try await colour(in: view) == "0,255,0")
        withExtendedLifetime(window) {}
    }
}

/// How a web view's load ended.
@MainActor
private final class LoadEnd: NSObject, WKNavigationDelegate {
    private(set) var hasFinished = false
    private(set) var hasFailed = false

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) { hasFinished = true }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) { hasFailed = true }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: any Error) {
        hasFailed = true
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { hasFailed = true }
}
