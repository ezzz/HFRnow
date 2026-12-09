import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// The « Vidéos » setting (#691): the player on a tap (default) or the plain link, through the settings, the model and the page.
@MainActor
struct ReaderVideosModeTests {
    /// Vimeo: YouTube has no player placeholder any more (#1564), the other providers keep LOT-108's.
    private let link = "https://vimeo.com/123"
    private let player = "https://player.vimeo.com/video/123"

    private func document(embedding: Bool) -> String {
        let embed = MessageEmbed(
            provider: .vimeo, sourceURL: url(link), embedURL: url(player)
        )
        let content = MessageContent(html: "<p><a class=\"cLink\" href=\"\(link)\">\(link)</a></p>", embeds: [embed])
        var page = readerPage(page: 1)
        page.messages[0].content = content
        page.messages[0].videoCards = ReaderMessage.videoCards(of: content)
        return TopicHTMLBuilder.document(for: page, token: 1, options: ReaderRenderOptions(embedsVideos: embedding))
    }

    /// Markup that would make the page load a video provider by itself: a frame, embed or media element, or a `src`-like attribute
    /// naming a provider host. The message's own `href` is a link, loaded only by a tap.
    private func providerLoads(in html: String) -> [String] {
        let elements = html.matches(of: /<(iframe|embed|object|video|audio|source)\b/).map { String($0.output.0) }
        let attributes = html.matches(of: #/
            (src|srcset|data|poster|data-src) \s* = \s* ["'] [^"']*
            (youtube\.com|youtu\.be|youtube-nocookie\.com|ytimg\.com|vimeo\.com|streamable\.com|dailymotion\.com)
            /#).map { String($0.output.0) }
        return elements + attributes
    }

    /// Stands for #691's « no request to a video provider before a tap » criterion (orchestrator's call: a pure test on the page, as
    /// the builder is pure HTML and makes no request), for the player: neither mode builds a frame, embed or player source before a tap.
    /// The one provider load left is #1037's thumbnail of a plain YouTube link, an operator decision, pinned below.
    @Test(arguments: [true, false])
    func neitherModeBuildsAPlayerOrFrameBeforeATap(embedding: Bool) {
        let html = document(embedding: embedding)
        #expect(providerLoads(in: html).isEmpty, "embedding \(embedding): \(providerLoads(in: html))")
        #expect(html.contains("href=\"\(link)\""), "the link is always there")
        #expect(html.contains("class=\"video\"") == embedding, "the placeholder is the only difference between the modes")
    }

    @Test func theProviderProbeSeesAFrameAndASrcSoTheTestCanFail() {
        #expect(!providerLoads(in: "<iframe src=\"https://www.youtube.com/embed/abc\"></iframe>").isEmpty)
        #expect(!providerLoads(in: "<img src=\"https://player.vimeo.com/x\">").isEmpty)
        #expect(providerLoads(in: "<a href=\"https://www.youtube.com/watch?v=abc\">l</a>").isEmpty)
    }

    /// A plain YouTube link, nested or top-level (#1564): #1037 gives it a thumbnail card (`ReaderVideoLinkTests`).
    private func cardDocument(embedding: Bool) -> String {
        let address = "https://youtu.be/dQw4w9WgXcQ"
        let content = MessageContent(html: "<p><b><a class=\"cLink\" href=\"\(address)\">\(address)</a></b></p>")
        var page = readerPage(page: 1)
        page.messages[0].content = content
        page.messages[0].videoCards = ReaderMessage.videoCards(of: content)
        return TopicHTMLBuilder.document(for: page, token: 1, options: ReaderRenderOptions(embedsVideos: embedding))
    }

    /// #1564: a top-level YouTube link, which LOT-035 detects as a player, gets the card and no placeholder, no pill: one rule for
    /// every YouTube link. Another provider's link keeps LOT-108's placeholder.
    @Test func aTopLevelYouTubeLinkIsACardNotAPlayerPlaceholder() {
        let address = "https://youtu.be/dQw4w9WgXcQ"
        let embed = MessageEmbed(
            provider: .youtube, sourceURL: url(address), embedURL: url("https://www.youtube.com/embed/dQw4w9WgXcQ")
        )
        var page = readerPage(page: 1)
        page.messages[0].content = MessageContent(
            html: "<p><a class=\"cLink\" href=\"\(address)\">\(address)</a></p>", embeds: [embed]
        )
        page.messages[0].videoCards = ReaderMessage.videoCards(of: page.messages[0].content)
        let html = TopicHTMLBuilder.document(for: page, token: 1)
        #expect(html.contains("class=\"video-card\" href=\"\(address)\""))
        #expect(!html.contains("class=\"video\"") && !html.contains("Vidéo YouTube · toucher pour lire"))
        #expect(!html.contains("youtube.com/embed"))
    }

    @Test func integratedShowsTheThumbnailCardOfAPlainYouTubeLink() {
        let html = cardDocument(embedding: true)
        #expect(html.contains("class=\"video-card\""))
        #expect(html.contains("class=\"video-thumb\""))
    }

    /// In « Intégrée » the thumbnail of #1037's card is the only provider load of the page (policy C, before any tap): no player, no frame.
    @Test func integratedLoadsOnlyTheThumbnailOfAPlainYouTubeLink() {
        let loads = providerLoads(in: cardDocument(embedding: true))
        #expect(loads.count == 1 && loads[0].contains("i.ytimg.com"), "\(loads)")
    }

    @Test func linkLeavesAPlainYouTubeLinkWithoutCardOrThumbnail() {
        let html = cardDocument(embedding: false)
        #expect(!html.contains("video-card") && !html.contains("video-thumb") && !html.contains("ytimg.com"))
        #expect(html.contains("href=\"https://youtu.be/dQw4w9WgXcQ\""), "the link stays a normal link")
    }

    @Test func embeddedIsTheDefaultOfTheRenderOptions() {
        #expect(ReaderRenderOptions().embedsVideos)
    }

    @Test func integratedKeepsThePlaceholderAndTheLinkOnlyAsALink() {
        let html = document(embedding: true)
        #expect(html.contains("class=\"video\""))
        #expect(html.contains("href=\"\(link)\""))
        #expect(!html.contains("<iframe") && !html.contains("youtube.com/embed"), "no provider before a tap")
    }

    @Test func linkLeavesTheVideoALinkWithNoPlaceholder() {
        let html = document(embedding: false)
        #expect(!html.contains("class=\"video\""))
        #expect(!html.contains("Vidéo Vimeo"))
        #expect(html.contains("href=\"\(link)\""), "the link stays a normal link")
        #expect(!html.contains("<iframe") && !html.contains("youtube.com/embed"))
    }

    @Test(arguments: [("yes", true), ("both", true), ("no", false), ("sometimes", true)])
    func theReaderReadsTheLegacyKey(raw: String, embeds: Bool) {
        let store = InMemorySettingsStore(["embedded_videos": .string(raw)])
        let settings = ReaderSettings.live(store: store, isOnWiFi: { true })
        #expect(settings.renderOptions().embedsVideos == embeds)
    }

    @Test func aFreshStoreEmbedsVideos() {
        let settings = ReaderSettings.live(store: InMemorySettingsStore(), isOnWiFi: { true })
        #expect(settings.renderOptions().embedsVideos)
    }

    @Test func theSettingsModelShowsTheChoiceAndWritesTheLegacyKey() {
        let store = InMemorySettingsStore()
        let model = TopicsSettingsModel(store: store)
        #expect(model.embedsVideos)
        #expect(store.rawValue(forKey: "embedded_videos") == nil, "creating writes nothing")
        model.embedsVideos = false
        #expect(store.rawValue(forKey: "embedded_videos") == .string("no"))
        model.embedsVideos = true
        #expect(store.rawValue(forKey: "embedded_videos") == .string("yes"))
    }

    @Test func choosingIntegratedAgainKeepsALegacyBoth() {
        let store = InMemorySettingsStore(["embedded_videos": .string("both")])
        let model = TopicsSettingsModel(store: store)
        #expect(model.embedsVideos)
        model.embedsVideos = true
        #expect(store.rawValue(forKey: "embedded_videos") == .string("both"))
    }
}
