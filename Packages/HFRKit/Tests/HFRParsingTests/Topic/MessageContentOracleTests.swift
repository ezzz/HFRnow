// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import SwiftSoup
import Testing
@testable import HFRParsing

/// Differential tests (ADR 0004): every message of the 20 LOT-003 topic oracles against `MessageContentNormalizer`.
/// The oracle is the legacy `toHTML:isMP:` output (`result.messages[].html`, `display_sig=no`, `display_images=yes`),
/// reduced to its `div#para…` element minus the `div.edited` trailer. Bytes are never compared (libxml2 serialization,
/// regex rewrites): the visible text and the typed values are (`docs/lots/LOT-034-content-normalization.md`, "Oracle coverage").
@Suite("Message content vs LOT-003 oracle")
struct MessageContentOracleTests {
    static let cases = MessageBlockOracleTests.cases

    @Test("Text, smileys, images and links equal the legacy rewrite", arguments: cases)
    func matchesOracle(caseID: String) throws {
        let map = try TopicOracle.loadMap()
        let entry = try #require(map[caseID])
        let oracle = try TopicOracle.load(caseID)
        let blocks = try MessageBlockParser.blocks(in: TopicOracle.capture(for: entry))
        try #require(blocks.count == oracle.result.messages.count, "\(caseID): block count")

        for (block, expected) in zip(blocks, oracle.result.messages) {
            let label = "\(caseID) message \(expected.index)"
            let content = try MessageContentNormalizer.normalize(contentHTML: block.contentHTML)
            let legacy = try LegacyContent(html: #require(expected.html, "\(label): html"))
            // The oracle ran with `embedded_videos=yes`: legacy replaced the video links it recognized by an iframe, text
            // included (LOT-035 territory). Those links are set aside here and counted against the oracle's iframes.
            let embedded = try Self.linksLegacyEmbedded(in: content.html)
            try #require(embedded.count == legacy.embeds, "\(label): links legacy turned into iframes")

            // Difference 8 (LOT-034, #755): legacy `LinkItem.m:74` @ 2440d79 deleted every `---------------` of a message, the
            // underlines members type included (`R1739a` messages 19 and 37); the normalizer keeps them. Removed the same way
            // here, before the whitespace, and counted (LESSONS 51).
            let ourText = try Self.text(of: content.html, excluding: embedded)
            let dashRuns = ourText.ranges(of: Self.legacyDeletedDashes).count
            #expect(dashRuns == Self.memberDashRuns["\(caseID) \(expected.index)", default: 0], "\(label): typed dash runs")
            #expect(Self.compact(ourText.replacing(Self.legacyDeletedDashes, with: "")) == legacy.text, "\(label): visible text")
            #expect(content.images.map(Self.imageKey) == legacy.images, "\(label): images")
            #expect(content.smileys.filter { $0.kind == .custom }.map(Self.smileyKey) == legacy.customSmileys, "\(label): custom smileys")
            #expect(
                content.smileys.filter { $0.kind == .standard }.map(Self.smileyKey) == legacy.standardSmileys, "\(label): standard smileys"
            )
            // Set aside one link per embedded URL, by count: a second link to the same video stays a link on both sides.
            var embeddedLeft = embedded
            let links = content.links.filter { link in
                guard let index = embeddedLeft.firstIndex(of: link.url) else { return true }
                embeddedLeft.remove(at: index)
                return false
            }.map(Self.linkKey)
            #expect(links == legacy.links, "\(label): links")
            #expect(embeddedLeft.isEmpty, "\(label): every embedded link was listed")
            #expect((content.signatureHTML != nil) == block.contentHTML.contains("<span class=\"signature\">"), "\(label): signature")
            // LOT-035: exactly the links legacy turned into iframes are embeds, with legacy's player (its start aside).
            #expect(content.embeds.map(\.sourceURL) == embedded, "\(label): embedded links")
            #expect(content.embeds.map { Self.withoutQuery($0.embedURL.absoluteString) } == legacy.players, "\(label): players")
            for html in [content.html, content.signatureHTML ?? ""] {
                #expect(!html.contains("javascript:") && !html.contains("<script") && !html.contains(" id="), "\(label): sanitized")
                #expect(html.firstMatch(of: /\son[a-z]+=/) == nil, "\(label): no event handler")
            }
        }
    }

    /// The LOT-003 oracles computed with other settings (`Fixtures/LOT-003-settings`, LOT-003 "other settings values").
    static let settingsCases = ["R21-sig-noimg-novid", "R26-sig", "R28-noimg-novid"]

    /// What legacy deleted in a body (`LinkItem.m:74` @ 2440d79): fifteen dashes, wherever they are.
    static let legacyDeletedDashes = String(repeating: "-", count: 15)
    /// The bodies where members typed fifteen dashes or more, by « case index », with the number of runs legacy deleted.
    static let memberDashRuns = ["R1739a 19": 4, "R1739a 37": 1]

    @Test("The settings case list covers the LOT-003-settings map (LOT-070 gate A)")
    func settingsCasesCoverTheMap() throws {
        #expect(Set(try TopicOracle.loadMap(folder: "LOT-003-settings").keys) == Set(Self.settingsCases))
    }

    /// With `display_sig=yes` legacy keeps HFR's `span.signature`; the normalizer returns it whatever the setting, and the
    /// app decides whether to show it. Images and videos off are app policies (LOT-108), not compared here.
    @Test("Signatures equal legacy's with display_sig=yes, and none is kept with display_sig=no", arguments: settingsCases)
    func signaturesFollowTheSettingsOracle(caseID: String) throws {
        let map = try TopicOracle.loadMap(folder: "LOT-003-settings")
        let entry = try #require(map[caseID])
        let oracle = try TopicOracle.load(caseID, folder: "LOT-003-settings")
        let blocks = try MessageBlockParser.blocks(in: TopicOracle.capture(for: entry))
        try #require(blocks.count == oracle.result.messages.count, "\(caseID): block count")
        let showsSignatures = caseID.contains("-sig")
        var compared = 0
        for (block, expected) in zip(blocks, oracle.result.messages) {
            let label = "\(caseID) message \(expected.index)"
            let html = try #require(expected.html, "\(label): html")
            let legacySpan = try SwiftSoup.parseBodyFragment(html).select("span.signature").first()
            guard showsSignatures else {
                #expect(legacySpan == nil, "\(label): no signature with display_sig=no")
                continue
            }
            let ours = try MessageContentNormalizer.normalize(contentHTML: block.contentHTML).signatureHTML
            let legacyText = try legacySpan.map { Self.withoutSeparator(Self.compact(try $0.text())) }
            #expect(try ours.map { Self.compact(try Self.text(of: $0)) } == legacyText.flatMap { $0.isEmpty ? nil : $0 }, "\(label)")
            compared += ours == nil ? 0 : 1
        }
        // Not vacuous: both pages carry signatures.
        #expect(!showsSignatures || compared > 0)
    }

    /// Legacy keeps the `---------------` line HFR puts before a signature; the normalizer drops it.
    static func withoutSeparator(_ compactText: String) -> String {
        let separator = String(repeating: "-", count: 15)
        guard compactText.hasPrefix(separator), !compactText.dropFirst(15).hasPrefix("-") else { return compactText }
        return String(compactText.dropFirst(15))
    }

    @Test("The corpus totals of LOT-003 RC3.9 are reproduced, so the comparison is not vacuous")
    func corpusTotals() throws {
        let map = try TopicOracle.loadMap()
        var signatures = 0, withCustomSmileys = 0, withImages = 0, links = 0, unresolvable = 0
        for caseID in Self.cases {
            let entry = try #require(map[caseID])
            let oracle = try TopicOracle.load(caseID)
            for (block, expected) in zip(try MessageBlockParser.blocks(in: TopicOracle.capture(for: entry)), oracle.result.messages) {
                let content = try MessageContentNormalizer.normalize(contentHTML: block.contentHTML)
                signatures += content.signatureHTML == nil ? 0 : 1
                withCustomSmileys += content.smileys.contains { $0.kind == .custom } ? 1 : 0
                withImages += content.images.isEmpty ? 0 : 1
                links += content.links.count
                unresolvable += try LegacyContent(html: #require(expected.html)).unresolvableLinks
            }
        }
        // P03m is R21's page again (same 40 posts, flag added): it adds exactly R21's share (9, 9, 5, 154, 1).
        // R1739a (#1739) adds 37 signatures, no custom smiley, 1 message with images and 720 links (the nesting tests repeat
        // two links in every block).
        #expect(signatures == 171)
        #expect(withCustomSmileys == 112)
        #expect(withImages == 42)
        #expect(links == 1358)
        // The `http://G3Ferrari / Optima` link of R20, R21 and P03m message 0 (HFR-PROTOCOL §6c LOT-034): the only legacy
        // link whose href is not a URL. A regression rejecting a class of real links would raise this count (LESSONS 51).
        #expect(unresolvable == 3)
    }

    // MARK: - Keys compared on both sides

    static func imageKey(_ image: MessageImage) -> String {
        "\(Self.urlKey(image.url))|\(image.linkURL.map(Self.urlKey) ?? "")"
    }

    static func smileyKey(_ smiley: MessageSmiley) -> String {
        "\(Self.urlKey(smiley.url))|\(smiley.code)"
    }

    static func linkKey(_ link: MessageLink) -> String {
        "\(Self.urlKey(link.url))|\(Self.compact(link.text))"
    }

    /// libxml2 percent-encodes the spaces of an attribute when serializing, our URLs are built from the raw value.
    static func urlKey(_ url: URL) -> String {
        url.absoluteString.removingPercentEncoding ?? url.absoluteString
    }

    /// Legacy deleted every `\n` of the content (audit C quirk 2) and libxml2 wrote U+00A0 raw: compare without whitespace.
    static func compact(_ text: String) -> String {
        text.filter { !$0.isWhitespace }
    }

    /// Visible text of a fragment, the links whose URL is in `excluding` removed first.
    static func text(of html: String, excluding: [URL] = []) throws -> String {
        guard let body = try SwiftSoup.parseBodyFragment(html).body() else { return "" }
        for link in try body.select("a[href]") where excluding.contains(try #require(URL(string: try link.attr("href")))) {
            try link.remove()
        }
        return try body.text()
    }

    /// `url` up to its query.
    static func withoutQuery(_ url: String) -> String {
        String(url.prefix { $0 != "?" })
    }

    /// The links of a normalized body that legacy turned into iframes (`ParseMessagesOperation.m:241-244, 260-264`,
    /// `LinkItem.m:149`): `a.cLink` two levels under the content element, text-only, on one of the four video hosts.
    static func linksLegacyEmbedded(in html: String) throws -> [URL] {
        guard let body = try SwiftSoup.parseBodyFragment(html).body() else { return [] }
        var embedded: [URL] = []
        for link in try body.select("a.cLink") where link.parent()?.parent() === body && link.children().isEmpty {
            let href = try link.attr("href")
            guard legacyVideoPatterns.contains(where: { href.firstMatch(of: $0) != nil }) else { continue }
            embedded.append(try #require(URL(string: href)))
        }
        return embedded
    }

    nonisolated(unsafe) static let legacyVideoPatterns = [
        /^http(?:s)?:\/\/(?:www.|m.|gaming.)?(youtu)be.com\/.+v=([\w-]+)\/?/,
        /^http(?:s)?:\/\/(youtu).be\/([\w-]+)\/?/,
        /^http(?:s)?:\/\/(vimeo).com\/(?:[a-zA-Z]+\/)*([0-9]+)/,
        /^https:\/\/(streamable).com\/([\w]+)\/?/
    ]

    /// The legacy content of one message, read back from the filled template.
    struct LegacyContent {
        var text: String
        var images: [String] = []
        var customSmileys: [String] = []
        var standardSmileys: [String] = []
        var links: [String] = []
        /// Video links legacy replaced by an iframe (`div.embedvideo`).
        var embeds = 0
        /// The `src` of those iframes, without their query (legacy's `?start=`), in page order.
        var players: [String] = []
        /// Legacy links whose `href` is not a URL, which the normalizer unwraps to text.
        var unresolvableLinks = 0

        init(html: String) throws {
            let document = try SwiftSoup.parseBodyFragment(html)
            let content = try #require(try document.select("div[id^=para]").first(), "oracle content element")
            try content.select("div.edited").remove()
            embeds = try content.select("div.embedvideo").count
            players = try content.select("div.embedvideo iframe").array().map { MessageContentOracleTests.withoutQuery(try $0.attr("src")) }
            text = MessageContentOracleTests.compact(try content.text())
            for element in try content.getAllElements().array().dropFirst() {
                switch element.tagName() {
                case "img":
                    try readImage(element)
                case "a" where !(try Self.wrapsLegacyImage(element)):
                    // Legacy fixed only the `/forum2.php` and `/hfr/` prefixes; the same resolver on both sides compares the rest.
                    guard let url = MessageContentNormalizer.normalizedURL(try element.attr("href"), relativeTo: HFRURL.base) else {
                        unresolvableLinks += 1
                        continue
                    }
                    links.append("\(MessageContentOracleTests.urlKey(url))|\(MessageContentOracleTests.compact(try element.text()))")
                default:
                    break
                }
            }
        }

        private mutating func readImage(_ image: Element) throws {
            let classes = try image.classNames()
            let source = try #require(HFRURL.absolute(try image.attr("src")), "oracle image URL")
            if classes.contains(MessageContentNormalizer.customSmileyClass) {
                // `onClick="window.location = 'oijlkajsdoihjlkjasdosmiley://smileycode/<code>/'+…"`, `'` escaped as `\'`.
                let onClick = try image.attr("onClick")
                let code = try #require(onClick.firstMatch(of: /smileycode\/(.*?)\/'\+encodeURIComponent/)?.output.1, "smiley code")
                customSmileys.append("\(MessageContentOracleTests.urlKey(source))|[:\(code.replacing("\\'", with: "'"))]")
            } else if classes.contains(MessageContentNormalizer.imageClass) {
                let link = try image.attr("longdesc")
                let linkKey = link.isEmpty ? "" : MessageContentOracleTests.urlKey(try #require(HFRURL.absolute(link), "longdesc"))
                images.append("\(MessageContentOracleTests.urlKey(source))|\(linkKey)")
            } else {
                standardSmileys.append("\(MessageContentOracleTests.urlKey(source))|\(try image.attr("alt"))")
            }
        }

        /// Legacy wraps every image, bare or linked, in a link (`LinkItem.m:173, 178`): that link is the image's, not a link.
        private static func wrapsLegacyImage(_ link: Element) throws -> Bool {
            let children = link.children()
            guard children.count == 1, let image = children.first, image.tagName() == "img" else { return false }
            return try image.classNames().contains(MessageContentNormalizer.imageClass) && link.ownRawText.allSatisfy(\.isWhitespace)
        }
    }
}
