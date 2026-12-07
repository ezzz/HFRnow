import Foundation
import HFRModels
import SwiftSoup
import Testing
@testable import HFRParsing

/// #1739: two BBCode nesting test messages of a real topic page (`R1739a`, anonymous, page 193 of topic 44688): the four quote
/// kinds nested up to five deep, with `[fixed]`, `[cpp]`, `[code=<lang>]` and spoilers at every level (HFR-PROTOCOL §6c "#1739").
/// The legacy oracle of the whole page is the LOT-003 case `R1739a` (block, quote, content and metadata suites); this suite holds
/// the facts of the two messages themselves, each read from the capture by an independent count (regex on the raw block).
@Suite("BBCode nesting test messages (R1739a, #1739)")
struct BBCodeNestingCaptureTests {
    static let capture = "R1739a-topic-page-bbcode-nesting-tests"
    static let deep = 2_489_338
    static let mixed = 2_494_690

    static func block(_ numreponse: Int) throws -> MessageBlock {
        try #require(try MessageBlockParser.blocks(in: Fixture.capture(capture)).first { $0.numreponse == numreponse })
    }

    /// Table classes of a fragment, counted on the raw markup (`<table … class="x"` whatever the attribute order).
    static func tableCount(_ kind: String, in html: String) -> Int {
        html.matches(of: /<table\b[^>]*\bclass="([^"]*)"/).filter { $0.output.1.split(separator: " ").contains(Substring(kind)) }.count
    }

    /// The deepest nesting of quote tables of a fragment, read with a stack over the raw `<table`/`</table>` tags.
    static func maxQuoteDepth(in html: String) -> Int {
        var stack: [Bool] = []
        var deepest = 0
        for match in html.matches(of: /<table\b[^>]*>|<\/table>/) {
            if match.output.hasPrefix("</") {
                _ = stack.popLast()
                continue
            }
            let isQuote = ["citation", "oldcitation", "quote"].contains { tableCount($0, in: String(match.output)) == 1 }
            stack.append(isQuote)
            deepest = max(deepest, stack.filter { $0 }.count)
        }
        return deepest
    }

    @Test("Both messages are blocks of the page, at their ranks (11 and 20 of 40)")
    func bothMessagesAreFound() throws {
        let blocks = try MessageBlockParser.blocks(in: Fixture.capture(Self.capture))
        #expect(blocks.count == 40)
        #expect(blocks.firstIndex { $0.numreponse == Self.deep } == 10)
        #expect(blocks.firstIndex { $0.numreponse == Self.mixed } == 19)
    }

    @Test("The capture holds what #1739 asked for: the four quote kinds, code, fixed and spoilers, nested", arguments: [
        (deep, ["oldcitation": 12, "citation": 12, "quote": 24, "spoiler": 48, "fixed": 48, "code": 96], 5),
        (mixed, ["oldcitation": 12, "citation": 24, "quote": 12, "spoiler": 21, "fixed": 21, "code": 42], 2)
    ])
    func captureShape(numreponse: Int, tables: [String: Int], depth: Int) throws {
        let html = try Self.block(numreponse).contentHTML
        for (kind, count) in tables {
            #expect(Self.tableCount(kind, in: html) == count, "\(numreponse) \(kind)")
        }
        #expect(Self.maxQuoteDepth(in: html) == depth, "\(numreponse)")
    }

    @Test("Every quote table is one quote, at the depth the raw tags give", arguments: [deep, mixed])
    func quotesMatchTheRawTables(numreponse: Int) throws {
        let html = try Self.block(numreponse).contentHTML
        let quotes = try MessageQuoteAnalyzer.quotes(inContentHTML: html)
        let tables = ["citation", "oldcitation", "quote"].map { Self.tableCount($0, in: html) }.reduce(0, +)
        #expect(quotes.count == tables)
        #expect(quotes.map(\.depth).max() == Self.maxQuoteDepth(in: html))
        // The same on the sanitized HTML of LOT-034.
        let content = try MessageContentNormalizer.normalize(contentHTML: html)
        #expect(try MessageQuoteAnalyzer.quotes(inContentHTML: content.html) == quotes)
    }

    @Test("Headers: « X a écrit : » names X; « X : » keeps its #t1 link and no author; the link-less oldcitation has neither",
          arguments: [deep, mixed])
    func quoteHeaders(numreponse: Int) throws {
        let html = try Self.block(numreponse).contentHTML
        let quotes = try MessageQuoteAnalyzer.quotes(inContentHTML: html)
        // Independent of the DOM: the header links in text order, with their text.
        let links = html.matches(of: /#t([0-9]+)" class="Topic">([^<]*)<\/a>/).map { (Int($0.output.1), String($0.output.2)) }
        let named = links.filter { $0.1.contains("a écrit") }
        #expect(quotes.compactMap(\.author) == named.map { _ in "user10" })
        #expect(quotes.compactMap(\.citedNumreponse) == links.compactMap(\.0))
        #expect(links.allSatisfy { $0.0 == 1 })
        // `X :` headers (no « a écrit ») exist only in the second message; legacy cut ten characters and found none either.
        #expect(links.count - named.count == (numreponse == Self.mixed ? 12 : 0))
        // The link-less `oldcitation` has no header element: an author quote with no author and no cited number.
        #expect(Self.tableCount("oldcitation", in: html) == 12)
        #expect(html.matches(of: /<table class="oldcitation"><tr class="none"><td><b class="s1">user9 a écrit <\/b> :/).count == 12)
        #expect(quotes.filter { $0.author == nil }.count == quotes.count - named.count)
        #expect(quotes.filter { $0.author == nil && $0.citedNumreponse != nil }.count == links.count - named.count)
    }

    @Test("Sanitized content keeps every table of the nesting, and no link inside [fixed]", arguments: [deep, mixed])
    func sanitizedContentKeepsTheNesting(numreponse: Int) throws {
        let raw = try Self.block(numreponse).contentHTML
        let content = try MessageContentNormalizer.normalize(contentHTML: raw)
        let body = try #require(try SwiftSoup.parseBodyFragment(content.html).body())
        for kind in ["citation", "oldcitation", "quote", "spoiler", "fixed", "code"] {
            #expect(try body.select("table.\(kind)").count == Self.tableCount(kind, in: raw), "\(numreponse) \(kind)")
        }
        // HFR escapes the tags of `[fixed]` (`&#091;url=…`): its text holds the BBCode and no `a`.
        for fixed in try body.select("table.fixed") {
            #expect(try fixed.select("a").isEmpty())
            #expect(try fixed.text().contains("[url=https://forum.hardware.fr/]lien[/url]"))
        }
    }
}
