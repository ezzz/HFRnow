import Foundation
import HFRModels
import HFRNetwork
@testable import SwiftHFR
import Testing

/// #1037: a plain YouTube link of a message shows its thumbnail; a tap opens the YouTube app (universal link only), else the
/// browser Réglages chooses. The thumbnail goes through the reader's cookie-less image client under policy C, and without it
/// nothing shows but the link (#1564). YouTube never uses LOT-108's player (#1564); the other providers' are untouched
/// (`VideoPlayerSheetTests`, `TopicHTMLBuilderTests`).
@MainActor
@Suite(.serialized)
struct ReaderVideoLinkTests: ReaderWebTesting {
    private static let address = "https://youtu.be/dQw4w9WgXcQ?t=5"
    private static let thumbnail = "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg"
    /// Nested in `<b>` so it is not one of LOT-035's top-level player candidates (those keep their placeholder, no card).
    private static let plainLink = "<p><b><a class=\"cLink\" href=\"\(address)\">\(address)</a></b></p>"

    // MARK: The markup

    private func html(for content: String, embeds: [MessageEmbed] = []) -> String {
        document(token: 1, content: content, embeds: embeds).html
    }

    @Test func aPlainLinkGetsACardWithNoPill() {
        let page = html(for: Self.plainLink)
        #expect(page.contains("class=\"video-card\" href=\"\(Self.address)\""))
        #expect(page.contains("data-post=\"7\""))
        #expect(page.contains("<img class=\"video-thumb\" src=\"\(Self.thumbnail)\" alt=\"\">"))
        // No pill (#1564): without the thumbnail nothing shows; the card names the provider for VoiceOver.
        #expect(!page.contains("video-pill") && !page.contains("toucher pour lire"))
        #expect(page.contains("aria-label=\"Vidéo YouTube\""))
        // The link text stays where the member wrote it.
        #expect(page.contains(">\(Self.address)</a></b>"))
    }

    /// The card's address is the posted text: a `URL` would write `é` as `%C3%A9`, and the reader matches the inline link by it.
    @Test func theCardKeepsTheAddressAsPosted() {
        let posted = "https://youtu.be/dQw4w9WgXcQ?si=é"
        let link = "<p><b><a class=\"cLink\" href=\"\(posted)\">\(posted)</a></b></p>"
        let page = html(for: link)
        #expect(page.contains("class=\"video-card\" href=\"\(posted)\""))
        #expect(!page.contains("%C3%A9"))
    }

    /// #1564: YouTube has no player placeholder, even for a link LOT-035 detects (top level); it gets the card.
    @Test func aTopLevelYouTubeLinkGetsTheCardAndNoPlaceholder() throws {
        let link = "<p><a class=\"cLink\" href=\"\(Self.address)\">\(Self.address)</a></p>"
        let page = html(for: link, embeds: [try Self.youTubeEmbed()])
        #expect(page.contains("class=\"video-card\" href=\"\(Self.address)\""))
        #expect(!page.contains("class=\"video\"") && !page.contains("toucher pour lire"))
    }

    /// Another provider keeps LOT-108's placeholder, untouched.
    @Test func aVimeoLinkKeepsItsPlayerPlaceholder() throws {
        let embed = MessageEmbed(
            provider: .vimeo, sourceURL: try #require(URL(string: "https://vimeo.com/123")),
            embedURL: try #require(URL(string: "https://player.vimeo.com/video/123"))
        )
        let link = "<p><a class=\"cLink\" href=\"https://vimeo.com/123\">https://vimeo.com/123</a></p>"
        let page = html(for: link, embeds: [embed])
        #expect(page.contains("<button type=\"button\" class=\"video\" data-post=\"7\" data-video=\"0\""))
        #expect(!page.contains("video-card"))
    }

    private static func youTubeEmbed() throws -> MessageEmbed {
        MessageEmbed(
            provider: .youtube, sourceURL: try #require(URL(string: address)),
            embedURL: try #require(URL(string: "https://www.youtube.com/embed/dQw4w9WgXcQ?start=5")), startSeconds: 5
        )
    }

    @Test func aNamedLinkOrAChannelGetsNoCard() {
        let named = "<p><b><a class=\"cLink\" href=\"\(Self.address)\">ma vidéo</a></b></p>"
        let channel = "<p><b><a class=\"cLink\" href=\"https://www.youtube.com/@chan\">https://www.youtube.com/@chan</a></b></p>"
        #expect(!html(for: named + channel).contains("video-card"))
    }

    @Test func theCardNeedsNoPolicyBeyondTheImageOne() {
        // The thumbnail is an ordinary image of the page: the CSP still only allows the reader's own scheme.
        #expect(TopicHTMLBuilder.contentSecurityPolicy.contains("img-src hfrreader:"))
        #expect(!html(for: Self.plainLink).contains("<script"))
    }

    // MARK: The thumbnail, through policy C

    private func domCount(_ selector: String, in controller: ReaderWebController) async throws -> Int? {
        let value = try await evaluate("return document.querySelectorAll(\"\(selector)\").length;", in: controller)
        return (value as? NSNumber)?.intValue
    }

    @Test func theThumbnailLoadsThroughTheCookielessClientAndTheCardShowsIt() async throws {
        let transport = imageTransport()
        let (controller, recorder) = makeController(transport: transport, autoLoad: true)
        controller.show(document(token: 1, content: Self.plainLink))
        #expect(await until { recorder.ready == [1] })
        #expect(await until(async: { (try? await domCount(".video-card.has-thumb", in: controller)) == 1 }))
        #expect(try await cardIsShown(in: controller))
        #expect(await transport.requests.contains { $0.url.absoluteString == Self.thumbnail })
        #expect(await transport.requests.allSatisfy { $0.headers["Cookie"] == nil && $0.headers["Referer"] == nil })
    }

    /// Whether the first card is drawn: the CSS hides a card until `has-thumb`, so a card without a thumbnail is no box at all.
    private func cardIsShown(in controller: ReaderWebController) async throws -> Bool {
        let script = "const card = document.querySelector(\"a.video-card\"); "
            + "return card !== null && getComputedStyle(card).display !== \"none\";"
        return (try await evaluate(script, in: controller) as? NSNumber)?.boolValue ?? false
    }

    @Test func aFailedThumbnailLeavesNothingButTheLink() async throws {
        let transport = MockTransport { request in HTTPResponse(statusCode: 404, url: request.url) }
        let (controller, recorder) = makeController(transport: transport, autoLoad: true)
        controller.show(document(token: 1, content: Self.plainLink))
        #expect(await until { recorder.ready == [1] })
        #expect(await until(async: { (try? await domCount("img.video-thumb", in: controller)) == 0 }))
        #expect(try await domCount(".video-card.has-thumb", in: controller) == 0)
        #expect(try await cardIsShown(in: controller) == false)
        #expect(try await domCount("button.image-tap, .image-link", in: controller) == 0)
        #expect(try await domCount(".content a.cLink", in: controller) == 1)
    }

    @Test func withImagesOnTapNothingIsRequestedAndNothingShows() async throws {
        let transport = imageTransport()
        let (controller, recorder) = makeController(transport: transport, autoLoad: false)
        controller.show(document(token: 1, content: Self.plainLink))
        #expect(await until { recorder.ready == [1] })
        #expect(await until(async: { (try? await domCount("img.video-thumb", in: controller)) == 0 }))
        #expect(try await domCount(".video-card.has-thumb", in: controller) == 0)
        #expect(try await cardIsShown(in: controller) == false)
        #expect(try await domCount("button.image-tap", in: controller) == 0)
        #expect(await !transport.requests.contains { $0.url.host() == "i.ytimg.com" })
    }

    // MARK: The tap

    @Test func aTapOnTheCardOrTheLinkTakesTheSamePathTheAppThenTheBrowserOfTheSettings() async throws {
        for selector in ["a.video-card", ".content a.cLink"] {
            let (controller, recorder) = makeController(transport: imageTransport(), autoLoad: true)
            let spy = OpenSpy(appTakesLinks: false)
            controller.linkMenuEnvironment = spy.environment
            controller.show(document(token: 1, content: Self.plainLink))
            #expect(await until { recorder.ready == [1] })
            _ = try await evaluate("document.querySelector(\"\(selector)\").click(); return true;", in: controller)
            let url = try #require(URL(string: Self.address))
            // The app is asked first (universal link only); none takes it, so the ordinary route decides (in-app browser or default
            // browser per Réglages, `TopicReaderModel.action(forLink:defaultBrowser:)`): never a second system open, never the player.
            #expect(await until { recorder.links == [url] }, "\(selector)")
            #expect(spy.opened == [OpenSpy.Opened(url: url, universalOnly: true)], "\(selector)")
            #expect(recorder.videos.isEmpty, "\(selector)")
            #expect(controller.webView.url == ReaderWebController.pageURL(token: 1))
        }
    }

    /// #1564: the operator's case, a top-level link with « Vidéos: Intégrée » (an embed is detected): the card and the link take the
    /// same decision as in the nested case, and the player is never asked for.
    @Test func aTopLevelLinkAndItsCardTakeTheSamePathAndNeverThePlayer() async throws {
        let link = "<p><a class=\"cLink\" href=\"\(Self.address)\">\(Self.address)</a></p>"
        for selector in ["a.video-card", ".content a.cLink"] {
            let (controller, recorder) = makeController(transport: imageTransport(), autoLoad: true)
            let spy = OpenSpy(appTakesLinks: false)
            controller.linkMenuEnvironment = spy.environment
            controller.show(document(token: 1, content: link, embeds: [try Self.youTubeEmbed()]))
            #expect(await until { recorder.ready == [1] })
            #expect(try await domCount("button.video", in: controller) == 0)
            _ = try await evaluate("document.querySelector(\"\(selector)\").click(); return true;", in: controller)
            let url = try #require(URL(string: Self.address))
            #expect(await until { recorder.links == [url] }, "\(selector)")
            #expect(spy.opened == [OpenSpy.Opened(url: url, universalOnly: true)], "\(selector)")
            #expect(recorder.videos.isEmpty, "\(selector)")
        }
    }

    /// Only the message's own text link is the card's link; the same address in a quote, or around a picture, is no card, but a tap on
    /// a YouTube link tries the app first wherever it is (`route(link:)`, #1564), then the browser of Réglages.
    @Test func theSameAddressInAQuoteOrAroundAPictureIsNotTheCardButStillTriesTheApp() async throws {
        let quoted = "<table class=\"citation\"><tr><td><a class=\"cLink\" href=\"\(Self.address)\">\(Self.address)</a></td></tr></table>"
        let picture = "<img src=\"https://forum-images.hardware.fr/i.png\">"
        let pictured = "<p><b><a class=\"cLink\" id=\"pic\" href=\"\(Self.address)\">\(picture)</a></b></p>"
        let (controller, recorder) = makeController(transport: imageTransport(), autoLoad: true)
        let spy = OpenSpy(appTakesLinks: false)
        controller.linkMenuEnvironment = spy.environment
        controller.show(document(token: 1, content: Self.plainLink + quoted + pictured))
        #expect(await until { recorder.ready == [1] })
        let url = try #require(URL(string: Self.address))
        _ = try await evaluate("document.querySelector(\"table a.cLink\").click(); return true;", in: controller)
        #expect(await until { recorder.links == [url] })
        _ = try await evaluate("document.getElementById(\"pic\").click(); return true;", in: controller)
        #expect(await until { recorder.links == [url, url] })
        #expect(spy.opened == [OpenSpy.Opened(url: url, universalOnly: true), OpenSpy.Opened(url: url, universalOnly: true)])
    }

    /// « Vidéos: Lien » (#691) leaves a plain link with no card, and the tap still follows the one rule (#1564): the YouTube app first
    /// (universal link only), then the browser of Réglages; a link to another site goes straight to it, with no app asked.
    @Test func withVideosOnLinkATapOnAYouTubeLinkTakesTheSameDecisionAsTheCard() async throws {
        let other = "https://example.org/page"
        let content = Self.plainLink + "<p><a class=\"cLink\" id=\"other\" href=\"\(other)\">\(other)</a></p>"
        let message = ReaderMessage(
            numreponse: 7, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: content)
        )
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: [message])
        let lien = TopicHTMLBuilder.document(for: page, token: 1, options: ReaderRenderOptions(embedsVideos: false))
        #expect(!lien.contains("video-card"))
        let (controller, recorder) = makeController(transport: imageTransport(), autoLoad: true)
        let spy = OpenSpy(appTakesLinks: false)
        controller.linkMenuEnvironment = spy.environment
        controller.show(ReaderDocument(token: 1, html: lien, anchor: nil, keepsScrollPosition: false))
        #expect(await until { recorder.ready == [1] })
        let url = try #require(URL(string: Self.address))
        _ = try await evaluate("document.querySelector(\".content a.cLink\").click(); return true;", in: controller)
        #expect(await until { recorder.links == [url] })
        #expect(spy.opened == [OpenSpy.Opened(url: url, universalOnly: true)])
        let site = try #require(URL(string: other))
        _ = try await evaluate("document.getElementById(\"other\").click(); return true;", in: controller)
        #expect(await until { recorder.links == [url, site] })
        #expect(spy.opened == [OpenSpy.Opened(url: url, universalOnly: true)], "no app is asked for another site")
    }

    /// A loaded picture inside a YouTube link is #912's tap: the page reports the link (`events.pictureLink`), the member confirms,
    /// and the confirmed YouTube link then tries the app first (#1564) before the browser of Réglages.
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
        _ = controller.handle(.videoLink(url: Self.address), in: document(token: 1))
        #expect(await until { spy.opened.count == 1 })
        try await Task.sleep(for: .milliseconds(200))
        #expect(spy.opened == [OpenSpy.Opened(url: try #require(URL(string: Self.address)), universalOnly: true)])
        #expect(recorder.links.isEmpty)
    }

    /// The card is hidden when no thumbnail loads, but its link still opens like the card (the hidden card is how the link is known).
    @Test func theLinkOpensTheSameWayWhenNoThumbnailLoaded() async throws {
        let (controller, recorder) = makeController(transport: imageTransport(), autoLoad: false)
        let spy = OpenSpy(appTakesLinks: false)
        controller.linkMenuEnvironment = spy.environment
        controller.show(document(token: 1, content: Self.plainLink))
        #expect(await until { recorder.ready == [1] })
        #expect(try await cardIsShown(in: controller) == false)
        _ = try await evaluate("document.querySelector(\".content a.cLink\").click(); return true;", in: controller)
        let url = try #require(URL(string: Self.address))
        #expect(await until { recorder.links == [url] })
        #expect(spy.opened == [OpenSpy.Opened(url: url, universalOnly: true)])
    }

    @Test func aPostedHttpLinkIsOpenedOverHTTPS() async throws {
        let (controller, _) = makeController(transport: imageTransport())
        let spy = OpenSpy(appTakesLinks: true)
        controller.linkMenuEnvironment = spy.environment
        _ = controller.handle(.videoLink(url: "http://youtu.be/abc123"), in: document(token: 1))
        #expect(await until { spy.opened.count == 1 })
        #expect(spy.opened.first?.url.absoluteString == "https://youtu.be/abc123")
    }

    /// The page's claim is checked again: only a YouTube video link opens, nothing else the markup could name.
    @Test func aVideoLinkTapThatIsNotAYouTubeVideoOpensNothing() async throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        let spy = OpenSpy(appTakesLinks: false)
        controller.linkMenuEnvironment = spy.environment
        for claim in ["https://example.org/watch?v=abc", "https://www.youtube.com/@chan", "javascript:alert(1)", "not a url", ""] {
            _ = controller.handle(.videoLink(url: claim), in: document(token: 1))
        }
        try await Task.sleep(for: .milliseconds(300))
        #expect(spy.opened.isEmpty && recorder.links.isEmpty)
    }

    @Test func anOpenComposerIgnoresTheTap() async throws {
        let (controller, _) = makeController(transport: imageTransport())
        let spy = OpenSpy(appTakesLinks: false)
        controller.linkMenuEnvironment = spy.environment
        controller.ignoresPageTaps = true
        _ = controller.handle(.videoLink(url: Self.address), in: document(token: 1))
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
