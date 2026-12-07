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

    /// The saving is in the tokenising and the toolbar re-extraction: the page costs a fraction of the four reads.
    @Test("One pass takes well under the four separate reads on a 40-message page", arguments: big)
    func onePassIsCheaper(name: String) throws {
        let html = try Fixture.capture(name)
        func best(_ work: () throws -> Void) rethrows -> Duration {
            var best = Duration.seconds(100)
            for _ in 0..<5 {
                let start = ContinuousClock.now
                try work()
                best = min(best, ContinuousClock.now - start)
            }
            return best
        }
        let four = try best { _ = try Self.separate(html) }
        let one = try best { _ = try TopicPageParser.parse(html: html, pageURL: Self.pageURL) }
        #expect(one < four * 0.75, "\(name): one pass \(one), four reads \(four)")
    }
}
