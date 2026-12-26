// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRParsing

/// #306 against the legacy oracle (#268): `result.fastAnswer` is what legacy's reader set in `setupFastAnswer:`
/// (`HFRswift/Wrapped/MessagesTableViewController.m:1556-1583` at `2440d79`): `isFavoritesOrRead`, the first `href` of the body
/// containing `delflag` (else `nonlu`), and `isRedFlagged`, that link holds `flagn0.gif`.
///
/// The two readings are compared where they read the same link: the function-bar link is also the first `delflag` href of the
/// page. Everywhere else the difference is intentional (LOT-033 spec, difference 5) and the captures are listed below.
@Suite("Topic page flag against the legacy oracle (#306, #268)")
struct TopicPageFlagOracleTests {
    /// The bar link is the first `delflag` href of the page: legacy and #306 read the same link.
    static let overlap = ["P03m", "R21", "R32b", "R33b", "R61d", "R61e", "R63a", "R63e",
             "R122a", "R122c", "R122d"]
    /// No `delflag` href anywhere and no `nonlu` href (anonymous pages, deleted conversations): legacy `""`, #306 nil.
    static let noLink = ["R20", "R22a", "R22b", "R23", "R24", "R26", "R27", "R27b", "R28", "R31", "R32a", "RA5", "R96c", "R96d", "R1739a"]
    /// Intentional difference (LOT-033 difference 5): private conversations have no flag, legacy's `isFavoritesOrRead` falls back
    /// to the `nonlu` (mark unread) link there. #306 gives nil; the unread link is `TopicPageMetadata`'s, compared with
    /// the oracle's `unreadable` by `TopicPageMetadataOracleTests`.
    static let unreadLinkOnly = ["RA1", "RA2", "RA3", "RA4", "RU1", "RU2", "R130a"]

    /// The folder of each case: `LOT-003-flag` holds the logged-in captures with the link that `LOT-003` lacked.
    static let folders = ["R33b": "LOT-003-flag", "R61d": "LOT-003-flag", "R61e": "LOT-003-flag",
                                  "R63a": "LOT-003-flag", "R63e": "LOT-003-flag",
                                  // M2 captures (#475): a locked topic and the two in-topic search pages, an MP thread.
                                  "R122a": "M2-readonly", "R122c": "M2-readonly", "R122d": "M2-readonly", "R130a": "M2-misc"]

    private func load(_ caseID: String) throws -> (oracle: FlagOracle, html: String) {
        let folder = "Fixtures/" + (Self.folders[caseID] ?? "LOT-003")
        let json = try Fixture.text("\(caseID).oracle", extension: "json", subdirectory: folder)
        let oracle = try JSONDecoder().decode(FlagOracle.self, from: Data(json.utf8))
        // `input.file` is `../captures/<name>.html`, relative to the oracle folder.
        let name = try #require(oracle.input.file.split(separator: "/").last).dropLast(".html".count)
        return (oracle, try Fixture.capture(String(name)))
    }

    /// Every `href` value of the page containing `needle`, in document order, entities `&amp;` decoded (independent of both parsers).
    private func hrefs(containing needle: String, in html: String) -> [String] {
        html.matches(of: #/href="([^"]*)"/#).map { String($0.output.1).replacing("&amp;", with: "&") }.filter { $0.contains(needle) }
    }

    /// The raw text of the first `tr` whose `class` holds `fondForum2Fonctions`, up to its first `</tr>` (the bar holds no
    /// nested row on the captures), read without either parser.
    private func barRow(in html: String) -> String? {
        guard let open = html.firstMatch(of: #/<tr[^>]*fondForum2Fonctions[^>]*>/#),
              let close = html[open.range.upperBound...].firstRange(of: "</tr>") else { return nil }
        return String(html[open.range.lowerBound..<close.lowerBound])
    }

    @Test("Overlap: the removal URL is legacy's isFavoritesOrRead and the red flag is legacy's isRedFlagged", arguments: overlap)
    func sameLinkSameFlag(caseID: String) throws {
        let (oracle, html) = try load(caseID)
        #expect(oracle.exception == nil)
        let legacy = oracle.result.fastAnswer
        // The precondition of the overlap, checked on the raw page: legacy's link is the first delflag href of the page,
        // and it is also the first delflag href of the function bar, the only place #306 reads.
        #expect(hrefs(containing: "delflag", in: html).first == legacy.isFavoritesOrRead)
        let bar = try #require(barRow(in: html))
        #expect(hrefs(containing: "delflag", in: bar).first == legacy.isFavoritesOrRead)
        #expect(!legacy.isUnreadable)

        let found = try #require(try TopicPageMetadataParser.parse(html: html, pageURL: oracle.input.currentURL).flag)
        let expected = try #require(URL(string: legacy.isFavoritesOrRead, relativeTo: URL(string: "https://forum.hardware.fr")))
        #expect(found.removalURL.absoluteString == expected.absoluteString)
        #expect((found.flag == .red) == legacy.isRedFlagged)
    }

    @Test("No delflag or nonlu link: legacy has none, #306 gives no flag", arguments: noLink)
    func noLinkNoFlag(caseID: String) throws {
        let (oracle, html) = try load(caseID)
        #expect(oracle.result.fastAnswer.isFavoritesOrRead.isEmpty)
        #expect(!oracle.result.fastAnswer.isRedFlagged)
        #expect(hrefs(containing: "delflag", in: html).isEmpty && hrefs(containing: "nonlu", in: html).isEmpty)
        #expect(try TopicPageMetadataParser.parse(html: html, pageURL: oracle.input.currentURL).flag == nil)
    }

    @Test("Intentional difference: on a private conversation legacy keeps the nonlu link, #306 gives no flag", arguments: unreadLinkOnly)
    func unreadLinkIsNotAFlag(caseID: String) throws {
        let (oracle, html) = try load(caseID)
        let legacy = oracle.result.fastAnswer
        #expect(legacy.isFavoritesOrRead.contains("/user/nonlu.php?"))
        #expect(legacy.isUnreadable && !legacy.isRedFlagged)
        #expect(hrefs(containing: "delflag", in: html).isEmpty)
        #expect(try TopicPageMetadataParser.parse(html: html, pageURL: oracle.input.currentURL).flag == nil)
    }

    @Test("Every topic oracle of LOT-003, LOT-003-flag and the M2 topic captures is in exactly one list")
    func listsCoverTheOracles() throws {
        let lists = Self.overlap + Self.noLink + Self.unreadLinkOnly
        #expect(Set(lists).count == lists.count)
        var mapped: Set<String> = []
        for folder in ["LOT-003", "LOT-003-flag", "M2-readonly", "M2-misc"] {
            let json = try Fixture.text("oracle-map", extension: "json", subdirectory: "Fixtures/\(folder)")
            let map = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
            // The M2 folders also hold list, form and response cases; only the topic pages carry a flag link.
            let entries = map.filter { folder.hasPrefix("LOT-") || (($0.value as? [String: Any])?["kind"] as? String) == "topic" }
            mapped.formUnion(entries.keys.map { $0.replacing(".html", with: "") })
        }
        #expect(Set(lists) == mapped)
    }
}

/// The part of a LOT-003 oracle these tests read; every field is required, so an `{exception}` or `null` export fails to decode.
private struct FlagOracle: Decodable {
    var exception: String?
    var input: FlagOracleInput
    var result: FlagOracleResult
}

private struct FlagOracleInput: Decodable {
    var currentURL: String
    var file: String
}

private struct FlagOracleResult: Decodable {
    var fastAnswer: FlagOracleFastAnswer
}

/// `result.fastAnswer`: what legacy's `setupFastAnswer:` set.
private struct FlagOracleFastAnswer: Decodable {
    var isFavoritesOrRead: String
    var isRedFlagged: Bool
    var isUnreadable: Bool
}
