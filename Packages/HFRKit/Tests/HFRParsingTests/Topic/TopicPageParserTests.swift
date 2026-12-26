// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRParsing

/// #1497: a topic page is read from one document. The single read must give what the four parsers give one by one.
@Suite("TopicPageParser — one document per page")
struct TopicPageParserTests {
    private static let pageURL = "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=1&post=1&page=1"
    /// The largest captures: 40 messages each, `R32b` with a poll.
    private static let big = ["R298b-topic-id-form-1711-logged-in", "R21-topic-p1-logged-in", "R32b-topic-poll-logged-in-not-voted"]

    private static func separate(_ html: String) throws -> TopicPageParse {
        let metadata = try TopicPageMetadataParser.parse(html: html, pageURL: pageURL)
        return TopicPageParse(
            metadata: metadata,
            blocks: try MessageBlockParser.blocks(in: html),
            actions: try MessageActionsParser.actions(in: html),
            poll: metadata.hasPoll ? try? PollParser.poll(in: html) : nil
        )
    }

    @Test("Every oracle capture reads the same in one pass as in four", arguments: MessageBlockOracleTests.cases)
    func sameAsSeparateParsers(caseID: String) throws {
        let entry = try #require(try TopicOracle.loadMap()[caseID])
        let html = try TopicOracle.capture(for: entry)
        try Self.expectSame(html)
    }

    @Test("The three largest captures read the same in one pass as in four", arguments: big)
    func bigCapturesMatch(name: String) throws {
        try Self.expectSame(try Fixture.capture(name))
    }

    private static func expectSame(_ html: String) throws {
        let one = try TopicPageParser.parse(html: html, pageURL: pageURL)
        let four = try separate(html)
        #expect(one.metadata == four.metadata)
        #expect(one.blocks == four.blocks)
        #expect(one.actions == four.actions)
        #expect(one.poll == four.poll)
        #expect(one.actions.count == one.blocks.count)
    }

    @Test("A page without a message or a poll gives empty parts, and skipping actions leaves them empty")
    func optionalParts() throws {
        let page = try TopicPageParser.parse(html: try Fixture.capture("R32b-topic-poll-logged-in-not-voted"), pageURL: Self.pageURL,
                                             readsActions: false, readsPoll: false)
        #expect(page.actions.isEmpty && page.poll == nil && !page.blocks.isEmpty)
    }

    @Test("A page that is not a topic reads as the separate parsers read it")
    func notATopic() throws {
        try Self.expectSame("<html><body><p>maintenance</p></body></html>")
        #expect(try TopicPageParser.parse(html: "", pageURL: Self.pageURL).blocks.isEmpty)
    }

    /// The saving is in the tokenising: the page is parsed into one document where the four reads parse it four times.
    /// Counts the document parses, not the time (#1733): a wall-clock ratio failed on shared runners.
    @Test("One pass parses the page once, where the separate reads parse it once each", arguments: big)
    func onePassParsesOnce(name: String) throws {
        let html = try Fixture.capture(name)
        func parses(_ work: () throws -> Void) rethrows -> Int {
            let counter = HTMLDocumentLoader.ParseCounter()
            try HTMLDocumentLoader.$parseCounter.withValue(counter) { try work() }
            return counter.count
        }
        let one = try parses { _ = try TopicPageParser.parse(html: html, pageURL: Self.pageURL) }
        let four = try parses { _ = try Self.separate(html) }
        #expect(one == 1, "\(name): one pass parsed the page \(one) times")
        #expect(four >= 3, "\(name): the counter must see the separate reads (\(four) parses)")
    }
}
