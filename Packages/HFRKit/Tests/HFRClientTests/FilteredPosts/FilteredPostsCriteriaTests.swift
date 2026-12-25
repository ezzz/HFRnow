// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRParsing
import Testing
@testable import HFRClient

/// The rules legacy's code leaves open, on the messages of `R20` (page 1 of topic 28563, anonymous).
@Suite("Post filter: criteria")
struct FilteredPostsCriteriaTests {
    private static func page() throws -> [(block: MessageBlock, quotes: [MessageQuote])] {
        try MessageBlockParser.blocks(in: try Capture.page("R20-topic-p1-anon")).map { block in
            (block, try MessageQuoteAnalyzer.quotes(inContentHTML: block.contentHTML))
        }
    }

    private static func kept(_ criteria: FilteredPostsCriteria) throws -> [Int] {
        try page().filter { criteria.keeps($0.block, quotes: $0.quotes) }.map(\.block.numreponse)
    }

    @Test("A minimum of 0 or less reads as 3, legacy's floor")
    func minimumFloor() throws {
        let three = try Self.kept(FilteredPostsCriteria(minimumQuoteCount: 3))
        #expect(!three.isEmpty)
        #expect(try Self.kept(FilteredPostsCriteria(minimumQuoteCount: 0)) == three)
        #expect(try Self.kept(FilteredPostsCriteria(minimumQuoteCount: -2)) == three)
        #expect(FilteredPostsCriteria(minimumQuoteCount: -2).effectiveMinimumQuoteCount == 3)
    }

    @Test("Pseudos compare without zero-width spaces and case: R20's first author is printed `user3` + U+200B")
    func pseudoKey() throws {
        let first = try #require(try Self.page().first)
        #expect(first.block.author == "user3")
        let criteria = FilteredPostsCriteria(minimumQuoteCount: 1_000, pseudo: "USER3\u{200B} ")
        #expect(criteria.keeps(first.block, quotes: first.quotes))
        let listed = FilteredPostsCriteria(minimumQuoteCount: 1_000, allowlist: ["User3"])
        #expect(listed.keeps(first.block, quotes: first.quotes))
    }

    @Test("A format character other than U+200B (BOM, word joiner, soft hyphen) is dropped like the reader does (#1552)")
    func pseudoKeyDropsEveryFormatCharacter() throws {
        let first = try #require(try Self.page().first)
        for (noise, name) in [("\u{FEFF}", "BOM"), ("\u{2060}", "word joiner"), ("\u{00AD}", "soft hyphen")] {
            let listed = FilteredPostsCriteria(minimumQuoteCount: 1_000, allowlist: ["us\(noise)er3"])
            #expect(listed.keeps(first.block, quotes: first.quotes), "allowlist entry with a \(name)")
            let own = FilteredPostsCriteria(minimumQuoteCount: 1_000, pseudo: "user3\(noise)")
            #expect(own.keeps(first.block, quotes: first.quotes), "own pseudo with a \(name)")
        }
    }

    @Test("A blank pseudo turns the account's rules off, so it never matches every message", arguments: [nil, "", " \u{200B}"])
    func blankPseudo(pseudo: String?) throws {
        #expect(try Self.kept(FilteredPostsCriteria(minimumQuoteCount: 1_000, pseudo: pseudo)).isEmpty)
    }

    @Test("Allowlisted authors are kept only when the allowlist is on")
    func allowlistSwitch() throws {
        let author = try #require(try Self.page().dropFirst().first?.block.author)
        let listed = try Self.kept(FilteredPostsCriteria(minimumQuoteCount: 1_000, allowlist: [author]))
        let unlisted = try Self.kept(FilteredPostsCriteria(minimumQuoteCount: 1_000, allowlist: [author], includesAllowlist: false))
        #expect(!listed.isEmpty)
        #expect(unlisted.isEmpty)
    }

    @Test("R20: a personal smiley named after the account (`[:user6]` in message 2666695 by user5) is a mention, as in legacy")
    func mentionBySmiley() throws {
        let message = try #require(try Self.page().first { $0.block.numreponse == 2666695 })
        #expect(message.block.author == "user5")
        #expect(!message.quotes.contains { $0.author == "user6" })
        #expect(FilteredPostsCriteria(minimumQuoteCount: 1_000, pseudo: "user6").keeps(message.block, quotes: message.quotes))
    }

    // MARK: - Rules on small models (no page state: the fields the rules read)

    @Test("A quote of the account counts at any depth, even when the content does not spell the pseudo the same way")
    func quoteAtAnyDepth() {
        // A header holding a zero-width space (HFR puts them in long pseudos, LOT-030) no longer spells the pseudo as text.
        let block = MessageBlock(numreponse: 2, author: "other", contentHTML: "<p>longpseu\u{200B}do a écrit :</p>")
        let criteria = FilteredPostsCriteria(minimumQuoteCount: 1_000, pseudo: "LongPseudo")
        #expect(criteria.keeps(block, quotes: [MessageQuote(author: "longpseudo", depth: 2)]))
        #expect(!criteria.keeps(block, quotes: [MessageQuote(author: nil, depth: 2), MessageQuote(author: "third")]))
    }

    @Test("The account key is the URL-encoded `md_user` (W03): own posts, quotes and mentions of `user two` are kept (#1293)")
    func encodedAccountKey() {
        let criteria = FilteredPostsCriteria(minimumQuoteCount: 1_000, pseudo: "user%20two")
        let own = MessageBlock(numreponse: 2, author: "user two", contentHTML: "<p>texte</p>")
        let other = MessageBlock(numreponse: 3, author: "other", contentHTML: "<p>texte</p>")
        let mention = MessageBlock(numreponse: 4, author: "other", contentHTML: "<p>merci user two</p>")
        #expect(criteria.keeps(own, quotes: []))
        #expect(criteria.keeps(other, quotes: [MessageQuote(author: "user two", depth: 1)]))
        #expect(criteria.keeps(mention, quotes: []))
        #expect(!criteria.keeps(other, quotes: [MessageQuote(author: "user three", depth: 1)]))
        // A key that does not decode as UTF-8 (accents: not captured, #140) is compared raw only.
        #expect(!FilteredPostsCriteria(minimumQuoteCount: 1_000, pseudo: "caf%E9").keeps(
            MessageBlock(numreponse: 5, author: "café", contentHTML: "<p>texte</p>"), quotes: []
        ))
    }

    @Test("Account key forms: raw, then percent-decoded when that differs and decodes as UTF-8")
    func accountKeyForms() {
        #expect(HFRText.accountKeyForms(of: "user2") == ["user2"])
        #expect(HFRText.accountKeyForms(of: "user%20two") == ["user%20two", "user two"])
        // Tolerance only: no capture shows HFR form-encoding a space as `+` in `md_user` (W03 shows URL-encoding).
        #expect(HFRText.accountKeyForms(of: "user+two") == ["user+two", "user two"])
        #expect(HFRText.accountKeyForms(of: "caf%E9") == ["caf%E9"])
    }

    @Test("Authors compare by key: case and zero-width spaces do not matter")
    func authorKey() {
        // Both sides go through the key: the author as given (LOT-030 already drops U+200B, this does not rely on it).
        let block = MessageBlock(numreponse: 2, author: "MEM\u{200B}BRE ", contentHTML: "<p>texte</p>")
        #expect(FilteredPostsCriteria(minimumQuoteCount: 1_000, pseudo: "membre").keeps(block, quotes: []))
        #expect(FilteredPostsCriteria(minimumQuoteCount: 1_000, allowlist: ["Mem\u{200B}bre"]).keeps(block, quotes: []))
    }
}
