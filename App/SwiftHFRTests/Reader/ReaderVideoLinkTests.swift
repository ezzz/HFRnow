import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// A video link is a plain link, as legacy (`ReaderSettings.swift:32`; no card, no player sheet, #1941). A tap on a YouTube video link
/// opens the YouTube app (universal link only), else the browser Réglages chooses (#1564).
@MainActor
@Suite(.serialized)
struct ReaderVideoLinkTests: ReaderWebTesting {
    private static let address = "https://youtu.be/dQw4w9WgXcQ?t=5"
    private static let plainLink = "<p><b><a class=\"cLink\" href=\"\(address)\">\(address)</a></b></p>"

    private static func youTubeEmbed() throws -> MessageEmbed {
        MessageEmbed(
            provider: .youtube, sourceURL: try #require(URL(string: address)),
            embedURL: try #require(URL(string: "https://www.youtube.com/embed/dQw4w9WgXcQ?start=5")), startSeconds: 5
        )
    }

    private static func vimeoEmbed() throws -> MessageEmbed {
        MessageEmbed(
            provider: .vimeo, sourceURL: try #require(URL(string: "https://vimeo.com/123")),
            embedURL: try #require(URL(string: "https://player.vimeo.com/video/123"))
        )
    }

    /// #1903, #1941: whatever an earlier build stored under `embedded_videos`, the page holds the links only: no placeholder, no
    /// card, nothing that loads a video provider before a tap.
    @Test(arguments: ["yes", "both", "no", "sometimes", nil] as [String?])
    func aVideoLinkStaysAPlainLink(raw: String?) throws {
        let store = InMemorySettingsStore(raw.map { ["embedded_videos": .string($0)] } ?? [:])
        let vimeo = "<p><a class=\"cLink\" href=\"https://vimeo.com/123\">https://vimeo.com/123</a></p>"
        var page = readerPage(page: 1)
        page.messages[0].content = MessageContent(html: Self.plainLink + vimeo, embeds: [try Self.youTubeEmbed(), try Self.vimeoEmbed()])
        let html = TopicHTMLBuilder.document(for: page, token: 1, options: ReaderSettings.live(store: store).renderOptions())
        #expect(html.contains("href=\"\(Self.address)\"") && html.contains("href=\"https://vimeo.com/123\""))
        for marker in ["class=\"video\"", "video-card", "ytimg.com", "<iframe", "player.vimeo.com", "youtube.com/embed"] {
            #expect(!html.contains(marker), "\(marker)")
        }
    }

    /// The one rule (#1564): the YouTube app first (universal link only), then the browser of Réglages; a link to another site goes
    /// straight to it, with no app asked. A YouTube link in a quote or around a picture's link takes the same path.
    @Test func aTapOnAYouTubeLinkTriesTheAppThenTheBrowserOfTheSettings() async throws {
        let other = "https://example.org/page"
        let quoted = "<table class=\"citation\"><tr><td><a class=\"cLink\" href=\"\(Self.address)\">\(Self.address)</a></td></tr></table>"
        let content = Self.plainLink + quoted + "<p><a class=\"cLink\" id=\"other\" href=\"\(other)\">\(other)</a></p>"
        let (controller, recorder) = makeController(transport: imageTransport(), autoLoad: true)
        let spy = OpenSpy(appTakesLinks: false)
        controller.linkMenuEnvironment = spy.environment
        controller.show(document(token: 1, content: content, embeds: [try Self.youTubeEmbed()]))
        #expect(await until { recorder.ready == [1] })
        let url = try #require(URL(string: Self.address))
        _ = try await evaluate("document.querySelector(\".content p a.cLink\").click(); return true;", in: controller)
        #expect(await until { recorder.links == [url] })
        #expect(spy.opened == [OpenSpy.Opened(url: url, universalOnly: true)])
        _ = try await evaluate("document.querySelector(\"table a.cLink\").click(); return true;", in: controller)
        #expect(await until { recorder.links == [url, url] })
        let site = try #require(URL(string: other))
        _ = try await evaluate("document.getElementById(\"other\").click(); return true;", in: controller)
        #expect(await until { recorder.links == [url, url, site] })
        #expect(spy.opened.count == 2, "no app is asked for another site")
        #expect(controller.webView.url == ReaderWebController.pageURL(token: 1))
    }

    private func domCount(_ selector: String, in controller: ReaderWebController) async throws -> Int? {
        let value = try await evaluate("return document.querySelectorAll(\"\(selector)\").length;", in: controller)
        return (value as? NSNumber)?.intValue
    }

    @Test func aLoadedPictureInAYouTubeLinkReportsTheLinkAndAConfirmedOneTriesTheApp() async throws {
        let picture = "<img class=\"hfrplusimg\" src=\"https://forum-images.hardware.fr/i.png\">"
        let content = "<p><b><a class=\"cLink\" href=\"\(Self.address)\">\(picture)</a></b></p>"
        let (controller, recorder) = makeController(transport: imageTransport(), autoLoad: true)
        let spy = OpenSpy(appTakesLinks: false)
        controller.linkMenuEnvironment = spy.environment
        var reported: [URL] = []
        controller.events.pictureLink = { reported.append($0) }
        controller.show(document(token: 1, content: content))
        #expect(await until { recorder.ready == [1] })
        #expect(await until(async: { (try? await domCount("img.hfrplusimg[data-viewer-src]", in: controller)) == 1 }))
        _ = try await evaluate("document.querySelector(\"img.hfrplusimg\").click(); return true;", in: controller)
        let url = try #require(URL(string: Self.address))
        #expect(await until { reported == [url] })
        #expect(spy.opened.isEmpty, "the confirmation comes first")
        var others: [ReaderLinkAction] = []
        controller.openConfirmed(.inAppBrowser(url), otherwise: { others.append($0) })
        #expect(await until { recorder.links == [url] })
        #expect(spy.opened == [OpenSpy.Opened(url: url, universalOnly: true)])
        let site = try #require(URL(string: "https://example.org/page"))
        controller.openConfirmed(.defaultBrowser(site), otherwise: { others.append($0) })
        #expect(others == [.defaultBrowser(site)])
        #expect(spy.opened.count == 1)
    }

    @Test func whenTheYouTubeAppTakesTheLinkNoBrowserOpens() async throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        let spy = OpenSpy(appTakesLinks: true)
        controller.linkMenuEnvironment = spy.environment
        controller.route(link: try #require(URL(string: Self.address)))
        #expect(await until { spy.opened.count == 1 })
        try await Task.sleep(for: .milliseconds(200))
        #expect(spy.opened == [OpenSpy.Opened(url: try #require(URL(string: Self.address)), universalOnly: true)])
        #expect(recorder.links.isEmpty)
    }

    @Test func aPostedHttpLinkIsOpenedOverHTTPS() async throws {
        let (controller, _) = makeController(transport: imageTransport())
        let spy = OpenSpy(appTakesLinks: true)
        controller.linkMenuEnvironment = spy.environment
        controller.route(link: try #require(URL(string: "http://youtu.be/abc123")))
        #expect(await until { spy.opened.count == 1 })
        #expect(spy.opened.first?.url.absoluteString == "https://youtu.be/abc123")
    }

    @Test func anOpenComposerIgnoresTheTap() async throws {
        let (controller, _) = makeController(transport: imageTransport())
        let spy = OpenSpy(appTakesLinks: false)
        controller.linkMenuEnvironment = spy.environment
        controller.ignoresPageTaps = true
        controller.route(link: try #require(URL(string: Self.address)))
        try await Task.sleep(for: .milliseconds(300))
        #expect(spy.opened.isEmpty)
    }
}

/// Records what the tap handed to the system, and answers like an iPhone with or without the YouTube app.
@MainActor
private final class OpenSpy {
    struct Opened: Equatable {
        let url: URL
        let universalOnly: Bool
    }

    var opened: [Opened] = []
    private let appTakesLinks: Bool

    init(appTakesLinks: Bool) { self.appTakesLinks = appTakesLinks }

    var environment: ReaderLinkMenu.Environment {
        ReaderLinkMenu.Environment(
            open: { [self] url, universalOnly in
                opened.append(Opened(url: url, universalOnly: universalOnly))
                return universalOnly ? appTakesLinks : true
            },
            copy: { _ in },
            savePhoto: { _ async throws(ImageSaveError) in }
        )
    }
}
