// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import SwiftSoup
import Testing
@testable import HFRParsing

/// Differential tests (ADR 0004) for LOT-032. The LOT-003 oracle exports no per-quote field: its legacy output of record is
/// `dicoHTML`, the content after `ParseMessagesOperation.m:191-226` (quote classes rewritten). The legacy-derivable subset
/// (how many quotes, which authors by the legacy rule) is recomputed from it here; the facts legacy never computed (cited
/// number, depth) are checked against the captures by an independent reader. See `docs/lots/LOT-032-quote-analysis.md`.
@Suite("Quote analysis vs LOT-003 oracle")
struct MessageQuoteOracleTests {
    /// Legacy author rule, `ParseMessagesOperation.m:200-203`: header text minus its last 10 characters, when longer than 10.
    private static func legacyAuthor(of table: Element) throws -> String? {
        guard let header = try table.select("[class=Topic]").first() else { return nil }
        let text = header.rawText
        return text.count > 10 ? String(text.dropLast(10)) : nil
    }

    private struct LegacyQuotes {
        var authors: [String] = []
        var anonymous = 0
        /// Author quotes legacy read no author from: no `Topic` header, or one of 10 characters or fewer (`X :`, R1739a).
        var unnamed = 0
        /// Author quotes without a header of their own, which legacy's descendant search gave the header of a quote nested in
        /// them (`findChildWithAttribute:`, `ParseMessagesOperation.m:200` @ 2440d79; the link-less `oldcitation` of R1739a).
        /// LOT-032 intentional difference: the analyzer reads a quote's own header only, so these have no author.
        var inherited = 0
    }

    /// The nearest enclosing quote table of an element (after legacy's rename, `citation` or `quote`).
    private static func enclosingQuote(of element: Element) -> Element? {
        var parent = element.parent()
        while let current = parent {
            if current.tagName() == "table", ["citation", "quote"].contains((try? current.attr("class")) ?? "") { return current }
            parent = current.parent()
        }
        return nil
    }

    /// What legacy produced for one message, read from the oracle HTML.
    private static func legacyQuotes(inOracleHTML html: String) throws -> LegacyQuotes {
        let body = try #require(try SwiftSoup.parseBodyFragment(html).body())
        var result = LegacyQuotes()
        for table in try body.select("table") {
            let classes = try table.attr("class")
            if classes == "citation" {
                let header = try table.select("[class=Topic]").first()
                if let header, enclosingQuote(of: header) !== table {
                    result.inherited += 1
                } else if let author = try legacyAuthor(of: table) {
                    result.authors.append(author)
                } else {
                    result.unnamed += 1
                }
            } else if classes == "quote" {
                result.anonymous += 1
            }
        }
        return result
    }

    /// The messages where legacy gave a header-less author quote the author of a quote nested in it, by « case index ».
    static let inheritedHeaders = ["R1739a 10": 6, "R1739a 19": 2]

    @Test("Authors and counts equal what legacy derived", arguments: MessageBlockOracleTests.cases)
    func matchesLegacy(caseID: String) throws {
        let map = try TopicOracle.loadMap()
        let entry = try #require(map[caseID])
        let oracle = try TopicOracle.load(caseID)
        let blocks = try MessageBlockParser.blocks(in: TopicOracle.capture(for: entry))
        try #require(blocks.count == oracle.result.messages.count, "\(caseID): block count")
        for (block, expected) in zip(blocks, oracle.result.messages) {
            let label = "\(caseID) message \(expected.index)"
            let legacy = try Self.legacyQuotes(inOracleHTML: try #require(expected.dicoHTML, "\(label): dicoHTML"))
            let quotes = try MessageQuoteAnalyzer.quotes(inContentHTML: block.contentHTML)
            // Exact: the legacy text keeps U+00A0 and U+200B, which the analyzer normalizes like `MessageBlock.author`.
            let legacyAuthors = legacy.authors.map { HFRText.normalizedPseudo($0.replacing("\u{00A0}", with: " ")) }
            #expect(quotes.compactMap(\.author) == legacyAuthors, "\(label): authors")
            #expect(
                quotes.filter { $0.author == nil }.count == legacy.anonymous + legacy.unnamed + legacy.inherited, "\(label): no author"
            )
            #expect(legacy.inherited == Self.inheritedHeaders["\(caseID) \(expected.index)", default: 0], "\(label): inherited")
        }
    }

    @Test("Cited numbers and depths on the corpus match an independent reading of the capture")
    func newFactsMatchCaptures() throws {
        let map = try TopicOracle.loadMap()
        var total = 0
        for caseID in MessageBlockOracleTests.cases {
            let blocks = try MessageBlockParser.blocks(in: TopicOracle.capture(for: try #require(map[caseID])))
            for block in blocks {
                let quotes = try MessageQuoteAnalyzer.quotes(inContentHTML: block.contentHTML)
                total += quotes.count
                // Independent of the DOM: the header links in text order, `#t<n>` right before `class="Topic"`.
                let fragments = block.contentHTML.matches(of: /#t([0-9]+)" class="Topic">/).compactMap { Int($0.output.1) }
                #expect(quotes.compactMap(\.citedNumreponse) == fragments, "\(caseID) \(block.numreponse): cited numbers")
                // A quote with a link and no author has a header without « a écrit » (`X :`, R1739a message 2494690 only).
                let verbless = block.contentHTML.matches(of: /#t[0-9]+" class="Topic">(?:(?!a écrit)[^<])*<\/a>/).count
                #expect(quotes.filter { $0.author == nil && $0.citedNumreponse != nil }.count == verbless, "\(caseID): unnamed links")
                let tableOpens = block.contentHTML.matches(of: /<table class="(?:citation|oldcitation|quote)">/).count
                #expect(quotes.count == tableOpens, "\(caseID) \(block.numreponse): quote count")
            }
        }
        #expect(total == 246, "126 citations + 9 anonymous quotes on the corpus (LOT-034 facts), R21's 15 again in P03m, R1739a's 96")
    }

    @Test("The one nested quote of the corpus: an anonymous quote inside a citation (R28, R32a, R32b message 27)")
    func nestedQuoteOfTheCorpus() throws {
        let map = try TopicOracle.loadMap()
        for (caseID, cited) in [("R28", 75_481_731), ("R32a", 26_360_875), ("R32b", 26_360_875)] {
            let blocks = try MessageBlockParser.blocks(in: TopicOracle.capture(for: try #require(map[caseID])))
            let quotes = try MessageQuoteAnalyzer.quotes(inContentHTML: blocks[27].contentHTML)
            try #require(quotes.count == 2, "\(caseID)")
            #expect(quotes[0].depth == 1 && quotes[0].author != nil && quotes[0].citedNumreponse == cited, "\(caseID)")
            #expect(quotes[1] == MessageQuote(author: nil, depth: 2, citedNumreponse: nil), "\(caseID)")
        }
    }

    @Test("The sanitized HTML of LOT-034 gives the same quotes as the raw content")
    func sameOnSanitizedContent() throws {
        let map = try TopicOracle.loadMap()
        for caseID in MessageBlockOracleTests.cases {
            let blocks = try MessageBlockParser.blocks(in: TopicOracle.capture(for: try #require(map[caseID])))
            for block in blocks {
                let raw = try MessageQuoteAnalyzer.quotes(inContentHTML: block.contentHTML)
                let content = try MessageContentNormalizer.normalize(contentHTML: block.contentHTML)
                #expect(try MessageQuoteAnalyzer.quotes(inContentHTML: content.html) == raw, "\(caseID) \(block.numreponse)")
            }
        }
    }
}
