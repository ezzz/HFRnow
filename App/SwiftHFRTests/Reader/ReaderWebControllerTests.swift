import Foundation
import HFRModels
import HFRNetwork
@testable import SwiftHFR
import Testing
import UIKit
import WebKit

private let rehostMedium = "https://img3.super-h.fr/images/2024/01/01/f0e1d2c3b4a5.md.jpg"
private let rehostFull = "https://img3.super-h.fr/images/2024/01/01/f0e1d2c3b4a5.jpg"

/// The real web view, driven end to end: what the page may run, request and navigate to.
///
/// Serialized, with long deadlines: a cold CI simulator starts WebKit's processes slowly, and parallel web views compete.
@MainActor
@Suite(.serialized)
struct ReaderWebControllerTests: ReaderWebTesting {
    @Test func thePageRunsNoScriptAndRoutesEveryImageThroughThePolicy() async throws {
        let transport = imageTransport()
        let (controller, recorder) = makeController(transport: transport)
        controller.show(document(token: 1))
        #expect(await until { recorder.ready == [1] }, "ready: \(recorder.ready), images: \(controller.imageRequests.count)")
        // Images settle after DOMContentLoaded.
        #expect(await until { controller.imageRequests.count >= 3 }, "image requests: \(controller.imageRequests)")
        #expect(await settled(controller))

        let title = try await evaluate("return document.title;", in: controller) as? String
        #expect(title == "Titre")
        let requested = Set(await transport.requests.map(\.url.absoluteString))
        #expect(requested == [
            "https://forum-images.hardware.fr/icones/smile.gif", "https://forum-images.hardware.fr/icones/none.gif",
            "https://forum-images.hardware.fr/avatars/a.png"
        ])
        #expect(controller.imageRequests.allSatisfy { $0.allowed }, "image requests: \(controller.imageRequests)")
        let placeholders = try await evaluate("return document.querySelectorAll('button.image-tap').length;", in: controller)
        #expect((placeholders as? NSNumber)?.intValue == 1)
        // A refused picture shows legacy's picture of a failed one, never its address (#2030).
        let blocked = try await evaluate(
            "return document.querySelector('img[alt=lan]').getAttribute('src');", in: controller
        ) as? String
        #expect(blocked == "hfrreader://resource/photoDefaultfailmini.png")
        let text = try await evaluate("return document.body.textContent;", in: controller) as? String
        #expect(text?.contains("192.168.1.1") == false)
        let frames = try await evaluate("return document.querySelectorAll('iframe').length;", in: controller)
        #expect((frames as? NSNumber)?.intValue == 1) // present in the markup, refused by frame-src and navigation
        #expect(controller.webView.url == ReaderWebController.pageURL(token: 1))
    }

    /// #2030: legacy's rule (`Classes/ObjCTopicHTMLRenderer.m:43` @ 87fe0d1c): `photoDefaultClic.png` when the address holds
    /// `https://reho.st`, `photoDefaultfailmini.png` otherwise; the link around the picture stays, and the page is then loaded.
    @Test func aFailedPictureShowsLegacysPlaceholder() async throws {
        let transport = MockTransport { request in HTTPResponse(statusCode: 404, url: request.url) }
        let (controller, recorder) = makeController(transport: transport, autoLoad: true)
        controller.show(document(token: 1, content: """
            <p><a href="https://example.com/x"><img id="linked" class="hfrplusimg" src="https://i.imgur.com/photo.jpg" alt="a"></a></p>
            <p><img id="rehost" class="hfrplusimg" src="https://reho.st/self/abc.jpg" alt="b"></p>
            """))
        let script = "return ['a img', 'p > img'].map((name) => { const img = document.querySelector(name);"
            + " return img.getAttribute('src') + ' ' + img.naturalWidth; });"
        let expected = ["hfrreader://resource/photoDefaultfailmini.png 40", "hfrreader://resource/photoDefaultClic.png 200"]
        #expect(await until(async: { (try? await self.evaluate(script, in: controller)) as? [String] == expected }))
        #expect(await until { recorder.loaded == [1] }, "ready: \(recorder.ready), loaded: \(recorder.loaded)")
        #expect(try await evaluate("return document.querySelector('a img').closest('a').href;", in: controller) as? String
            == "https://example.com/x")
    }

    /// #2030: a page that never says ready is shown after 5 s and its spinner ends after 10 s (`scheduleLoadGuards`,
    /// `MessagesView.swift:1417-1440` @ 87fe0d1c). The clock runs out at once here, long before WebKit can answer.
    @Test func aPageThatNeverSaysReadyIsShownAfterLegacysLimits() async {
        let (controller, recorder) = makeController(transport: imageTransport())
        let waits = Locked<[Duration]>([])
        controller.loadGuardClock = { waits.set(waits.value + [$0]) }
        controller.show(document(token: 1))
        await controller.loadGuard?.value
        #expect(waits.value == [.seconds(5), .seconds(5)])
        #expect(recorder.ready == [1] && recorder.loaded == [1])
    }

    /// A page that is ready ends the watch: nothing is reported twice.
    @Test func aReadyPageEndsTheWatch() async {
        let (controller, recorder) = makeController(transport: imageTransport())
        let clock = ReaderGate()
        controller.loadGuardClock = { _ in await clock.wait() }
        controller.show(document(token: 1))
        let watch = controller.loadGuard
        #expect(await until { recorder.ready == [1] })
        #expect(controller.loadGuard == nil)
        await clock.open()
        await watch?.value
        #expect(recorder.ready == [1])
    }

    /// A loopback server stands for the provider: the embed and source URLs of one video point at it, so any request WebKit
    /// itself makes for them (frame, preload, prefetch, link) is a connection it counts. A second video names the real
    /// providers, for the page text.
    /// A video link is a plain link (#1941): no placeholder, no frame, nothing of the provider before a tap on the link.
    @Test func aVideoLinkRequestsNothingFromTheProvider() async throws {
        let server = try ConnectionCounter()
        defer { server.stop() }
        try await server.ready()
        let remote = "http://127.0.0.1:\(server.port)"
        let local = MessageEmbed(
            provider: .streamable, sourceURL: try #require(URL(string: "\(remote)/watch")),
            embedURL: try #require(URL(string: "\(remote)/embed/abc"))
        )
        let youtube = MessageEmbed(
            provider: .youtube, sourceURL: try #require(URL(string: "https://www.youtube.com/watch?v=abc")),
            embedURL: try #require(URL(string: "https://www.youtube.com/embed/abc"))
        )
        let transport = imageTransport()
        let (controller, recorder) = makeController(transport: transport)
        let content = "<p>vidéo <a href=\"\(remote)/watch\">lien</a></p>"
        controller.show(document(token: 1, content: content, embeds: [local, youtube]))
        #expect(await until { recorder.ready == [1] }, "ready: \(recorder.ready)")
        #expect(await settled(controller))
        try await Task.sleep(for: .seconds(1)) // absence cannot be polled: give a late request time to arrive
        let frames = try await evaluate("return document.querySelectorAll('iframe').length;", in: controller)
        #expect((frames as? NSNumber)?.intValue == 0)
        #expect(server.connections == 0, "WebKit contacted the provider stand-in before the tap")
        let page = try await evaluate("return document.documentElement.outerHTML;", in: controller) as? String
        #expect(page?.contains("class=\"video\"") == false && page?.contains("video-card") == false)
        #expect(page?.contains("youtube") == false && page?.contains("ytimg") == false && page?.contains("/embed/") == false)
        let hosts = await transport.requests.compactMap { $0.url.host() } + controller.imageRequests.compactMap { $0.requested.host() }
        #expect(!hosts.contains { $0.contains("youtube") || $0.contains("ytimg") || $0 == "127.0.0.1" })
        #expect(controller.webView.url == ReaderWebController.pageURL(token: 1))
    }

    /// Positive control: a load WebKit does make reaches the same recorder, so the zero above is not a blind spot.
    @Test func theProviderStandInRecorderSeesAWebKitLoad() async throws {
        let server = try ConnectionCounter()
        defer { server.stop() }
        try await server.ready()
        let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        webView.load(URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(server.port)/probe"))))
        #expect(await until { server.connections >= 1 }, "connections: \(server.connections)")
    }

    @Test func theStylesheetLoadsAndASpoilerOpensOnTap() async throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(document(token: 1))
        #expect(await until { recorder.ready == [1] }, "ready: \(recorder.ready), images: \(controller.imageRequests.count)")
        let visibility = "return getComputedStyle(document.querySelector('div.masque')).visibility;"
        #expect(await until(async: { (try? await self.evaluate(visibility, in: controller) as? String) == "hidden" }))
        _ = try await evaluate("document.querySelector('table.spoiler td').click(); return true;", in: controller)
        #expect(try await evaluate(visibility, in: controller) as? String == "visible")
    }

    @Test func aTapLoadsAThirdPartyImageThroughTheCookielessClient() async throws {
        let transport = imageTransport()
        let (controller, recorder) = makeController(transport: transport)
        controller.show(document(token: 1))
        #expect(await until { recorder.ready == [1] }, "ready: \(recorder.ready), images: \(controller.imageRequests.count)")
        #expect(await transport.requests.contains { $0.url.host() == "i.imgur.com" } == false)
        _ = try await evaluate("document.querySelector('button.image-tap').click(); return true;", in: controller)
        #expect(await until { controller.imageRequests.contains { $0.requested.host() == "i.imgur.com" && $0.allowed } })
        let fetched = await until(async: { await transport.requests.contains { $0.url.absoluteString == "https://i.imgur.com/photo.jpg" } })
        #expect(fetched)
        #expect(await transport.requests.allSatisfy { $0.headers["Cookie"] == nil && $0.headers["Referer"] == nil })
    }

    @Test func theImageModeLoadsThirdPartyImagesWithoutATap() async throws {
        let transport = imageTransport()
        let (controller, recorder) = makeController(transport: transport, autoLoad: true)
        controller.show(document(token: 1))
        #expect(await until { recorder.ready == [1] }, "ready: \(recorder.ready), images: \(controller.imageRequests.count)")
        #expect(await until { controller.imageRequests.contains { $0.requested.host() == "i.imgur.com" } })
        #expect(!controller.imageRequests.contains { $0.requested.host() == "192.168.1.1" })
    }

    @Test func aTappedLinkLeavesTheReaderToTheApp() async throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(document(token: 1))
        #expect(await until { recorder.ready == [1] }, "ready: \(recorder.ready), images: \(controller.imageRequests.count)")
        _ = try await evaluate("document.querySelector('a[href=\"https://example.com/page\"]').click(); return true;", in: controller)
        #expect(await until { recorder.links == [URL(string: "https://example.com/page")] })
        #expect(controller.webView.url == ReaderWebController.pageURL(token: 1))
    }

    @Test func onlyTheLatestDocumentReportsReady() async throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(document(token: 1))
        controller.show(document(token: 2, content: "<p>deux</p>"))
        #expect(await until { recorder.ready.contains(2) })
        #expect(await settled(controller))
        #expect(recorder.ready == [2])
        let text = try await evaluate("return document.querySelector('.content').textContent;", in: controller) as? String
        #expect(text == "deux")
    }

    /// A real page (`R28`: 42 posted images, spoiler, smileys) in tap mode: only forum images reach the client.
    @Test func aRealPageRequestsOnlyForumImagesBeforeATap() async throws {
        let page = try LiveTopicPageSourceTests.readerPage(of: "R28-topic-images-videos-anon.html")
        let posted = page.messages.flatMap(\.content.images)
        #expect(!posted.isEmpty)
        let transport = imageTransport()
        let (controller, recorder) = makeController(transport: transport)
        controller.show(ReaderDocument(
            token: 1, html: TopicHTMLBuilder.document(for: page, token: 1), anchor: nil, keepsScrollPosition: false
        ))
        #expect(await until { recorder.ready == [1] }, "ready: \(recorder.ready)")
        #expect(await settled(controller))
        let hosts = Set(await transport.requests.compactMap { $0.url.host() })
        #expect(hosts.isSubset(of: ["forum-images.hardware.fr"]), "requested: \(hosts)")
        let placeholders = try await evaluate("return document.querySelectorAll('button.image-tap').length;", in: controller)
        #expect(((placeholders as? NSNumber)?.intValue ?? 0) > 0)
        let title = try await evaluate("return document.title;", in: controller) as? String
        #expect(title == page.title)
    }

    /// The page's own forum images (avatar) always load: only the rendition's host tells what these tests are about.
    private func renditionPage() -> ReaderDocument {
        document(token: 1, content: "<p><img class=\"hfrplusimg\" src=\"\(rehostMedium)\" alt=\"capture\"></p>")
    }

    @Test func aPageImageIsLoadedAtItsFullSizeAddress() async throws {
        let transport = imageTransport()
        let (controller, recorder) = makeController(transport: transport, autoLoad: true)
        controller.show(renditionPage())
        #expect(await until { recorder.ready == [1] })
        #expect(await until(async: { await transport.rehostRequests().count >= 1 }))
        #expect(await transport.rehostRequests() == [rehostFull])
    }

    @Test func aFailingFullSizeFetchLoadsThePostedAddressInstead() async throws {
        let transport = MockTransport { request in
            if request.url.absoluteString == rehostFull { return HTTPResponse(statusCode: 404, headers: [:], url: request.url) }
            return HTTPResponse(statusCode: 200, headers: ["Content-Type": "image/png"], url: request.url, body: readerTestPixel)
        }
        let (controller, recorder) = makeController(transport: transport, autoLoad: true)
        controller.show(renditionPage())
        #expect(await until { recorder.ready == [1] })
        #expect(await until(async: { await transport.rehostRequests().count >= 2 }))
        #expect(await transport.rehostRequests() == [rehostFull, rehostMedium])
    }

    @Test func withoutATapNothingIsFetchedForARendition() async throws {
        let transport = imageTransport()
        let (controller, recorder) = makeController(transport: transport, autoLoad: false)
        controller.show(renditionPage())
        #expect(await until { recorder.ready == [1] })
        try await Task.sleep(for: .milliseconds(500))
        #expect(await transport.rehostRequests().isEmpty)
    }
}

/// LOT-111: landing on a message and reporting the topmost one, in the real web view.
@MainActor
@Suite(.serialized)
struct ReaderLandingWebTests: ReaderWebTesting {
    private func landingDocument(anchor: Int?) -> ReaderDocument {
        func message(_ number: Int, height: Int) -> ReaderMessage {
            ReaderMessage(
                numreponse: number, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "", editNote: nil, quotedByCount: nil,
                content: MessageContent(html: "<div style=\"height:\(height)px\">m\(number)</div>")
            )
        }
        let page = ReaderPage(
            topicID: readerTopic, title: "T", currentPage: 1, maxPage: 1, messages: [message(1, height: 3000), message(2, height: 3000)]
        )
        return ReaderDocument(
            token: 1, html: TopicHTMLBuilder.document(for: page, token: 1), anchor: anchor, keepsScrollPosition: false
        )
    }

    @Test func aDocumentLandsOnItsAnchorAndReportsTheTopmostMessageOnceScrollingStops() async throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        let reports = PositionReports()
        controller.events.position = { post, _ in reports.posts.append(post) }
        controller.show(landingDocument(anchor: 2))
        #expect(await until { recorder.ready == [1] })
        let top = "return Math.round(document.getElementById('t2').getBoundingClientRect().top);"
        #expect(await until(async: { (try? await self.evaluate(top, in: controller) as? Int) == 0 }))
        // Scrolling stops on message 2: it is reported, which also ends the landing's second chance (`WebKitResetWatch`). Going
        // back before that report lets the scroll view's arrival at its top be taken for WebKit's late reset: the landing runs
        // again and only 2 is reported, the likely cause of jobs 133110414600 and 133160363316 (#934, read from the code; a
        // failure message says whether the watch still runs).
        let landed = await until { reports.posts == [2] }
        #expect(landed, "reported: \(reports.posts)")
        // Back to the top until the page and the scroll view are both there.
        let back = await scrollPage(toScrollY: 0, in: controller)
        let backState = await back ? "" : scrollState(of: controller)
        #expect(back, "the page never came back to the top: \(backState)")
        let reported = await until { reports.posts.contains(1) }
        let reportedState = await reported ? "" : scrollState(of: controller)
        #expect(reported, "reported: \(reports.posts), \(reportedState)")
    }

    /// A document that opens at its end shows the end of the page, not the start of a last message taller than the screen (legacy
    /// `scrollToBottom`, `MessagesView.swift:2681-2718` @ 87fe0d1c, #2032).
    @Test func aDocumentThatOpensAtItsEndLandsThere() async throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        var document = landingDocument(anchor: nil)
        document.opensAtEnd = true
        controller.show(document)
        #expect(await until { recorder.ready == [1] })
        let below = "return Math.round(document.documentElement.scrollHeight - window.scrollY - window.innerHeight);"
        let landed = await until(async: { ((try? await self.evaluate(below, in: controller) as? Int) ?? 999) <= 2 })
        let state = await landed ? "" : scrollState(of: controller)
        #expect(landed, "\(state)")
        #expect(await until { controller.isNearPageEnd }, "the scroll view follows the page")
    }
}

private extension MockTransport {
    /// The `img3.super-h.fr` addresses requested so far, in order.
    func rehostRequests() async -> [String] {
        requests.filter { $0.url.host() == "img3.super-h.fr" }.map(\.url.absoluteString)
    }
}

/// The messages the web view reported as topmost.
@MainActor
final class PositionReports {
    var posts: [Int] = []
}
