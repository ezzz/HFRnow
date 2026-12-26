// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRParsing

/// LOT-038: the MPStorage thread on the MP list and its document, against the LOT-004 storage oracles and the raw captures.
@Suite("MPStorage page parser")
struct MPStoragePageParserTests {
    /// The URL legacy's `find` requested for page 1 (`MPStorage.m:694`), as every `S-find-*` oracle records it.
    static let listURL = "https://forum.hardware.fr/forum1.php?config=hfr.inc&cat=prive&page=1&subcat=&sondage=0&owntopic=0"
        + "&trash=0&trash_post=0&moderation=0&new=0&nojs=0&subcatgroup=0"

    @Test("find reproduces the legacy oracle: the post id on page 1, nothing on R13a",
          arguments: ["S-find-R13u1", "S-find-R13u1b", "S-find-R13a"])
    func findMatchesOracle(_ caseID: String) throws {
        let oracle = try StorageOracle.load(caseID)
        #expect(oracle.requestedURLs == [Self.listURL])
        let html = try Fixture.capture(try #require(oracle.responses.first))
        let search = try MPStoragePageParser.findThread(in: html, pageURL: Self.listURL)
        if let post = oracle.postID {
            #expect(oracle.returned)
            // Legacy returned the first storage row; the parser lists every one, first row first (#1200 P1).
            #expect(search.candidates == [try #require(Int(post))])
        } else {
            #expect(!oracle.returned)
            #expect(search.candidates.isEmpty)
            // Legacy issued one GET: its pager read one page, so there is no next page to walk to.
            #expect(search.navigation.nextPath == nil)
            #expect(search.navigation.last == 1)
        }
    }

    @Test("S-find-R333b: legacy reads page 1 (R333a), then page 2 (R333b), and stops at the first storage row; so does the parser (#333)")
    func findOnPageTwoMatchesOracle() throws {
        let oracle = try StorageOracle.load("S-find-R333b")
        #expect(oracle.responses == ["R333a-mp-list-p1-storage-pushed-to-p2", "R333b-mp-list-p2-storage-row-first"])
        // Legacy builds page N's URL itself (`MPStorage.m:694`) and recurses while N < the pager's last page (`:731-732`).
        let pageTwoURL = Self.listURL.replacing("&page=1&", with: "&page=2&")
        #expect(oracle.requestedURLs == [Self.listURL, pageTwoURL])
        #expect(oracle.returned)
        let postText = try #require(oracle.postID)
        let post = try #require(Int(postText))

        let pageOne = try MPStoragePageParser.findThread(in: Fixture.capture(oracle.responses[0]), pageURL: Self.listURL)
        #expect(pageOne.candidates.isEmpty, "R333a holds no storage row")
        let navigation = pageOne.navigation
        #expect(navigation.current == 1)
        #expect(navigation.nextPath != nil)

        // R333b holds two storage-subject rows, both behind `[non lu]`: row 1 and row 16. Legacy returns inside the row
        // loop (`MPStorage.m:723`), so its `sPostId` is row 1's thread, never row 16's. The parser lists both, row 1
        // first, so the transport tries row 1 first and takes it when its first message is the account's (#1200 P1).
        let pageTwo = try Fixture.capture(oracle.responses[1])
        let rows = try PrivateMessageListParser.parse(pageTwo, pageURL: pageTwoURL).threads
        let storageRows = rows.indices.filter { MPStoragePageParser.isStorageSubject(rows[$0].summary.title) }
        #expect(storageRows.map { $0 + 1 } == [1, 16])
        #expect(storageRows.allSatisfy { rows[$0].isUnreadByOthers })
        let rowPosts = storageRows.map { rows[$0].summary.topicID?.topic }
        #expect(rowPosts.first == post)
        #expect(rowPosts.last != post)
        let rowPostIDs = rowPosts.compactMap { $0 }
        #expect(try MPStoragePageParser.findThread(in: pageTwo, pageURL: pageTwoURL).candidates == rowPostIDs)
        #expect(rowPostIDs.first == post)
        #expect(rowPostIDs.count == 2)
    }

    @Test("The storage row of R13u1 carries HFR's [non lu] marker and is still found")
    func findsMarkedRow() throws {
        let html = try Fixture.capture("R13u1-mp-list-recipient-unread")
        #expect(html.contains("<span class=\"red\" title=\"Ce message n'a pas été lu par : user117\">[non lu]</span> <a href="))
        #expect(try MPStoragePageParser.findThread(in: html, pageURL: Self.listURL).candidates == [3_157_083])
    }

    @Test("Only the subject itself, with or without the [non lu] prefix, is the storage thread")
    func subjectMatchIsExact() {
        let subject = MPStorageDocument.subject
        #expect(MPStoragePageParser.isStorageSubject(subject))
        #expect(MPStoragePageParser.isStorageSubject("[non lu] \(subject)"))
        for title in ["Re: \(subject)", "\(subject) bis", "x\(subject)", subject.uppercased(), "[non lu]\(subject)", "", "[non lu] "] {
            #expect(!MPStoragePageParser.isStorageSubject(title), "\(title)")
        }
    }

    @Test("R60a: numreponse and document equal the oracle's sNumRep and dData")
    func readMatchesOracle() throws {
        let oracle = try StorageOracle.load("R60a")
        let html = try Fixture.capture("R60a-mpstorage-thread-first-post")
        guard case .storage(let message) = try MPStoragePageParser.readDocument(in: html) else {
            Issue.record("R60a is the storage thread")
            return
        }
        #expect(message.numreponse == Int(try #require(oracle.numreponse)))
        let expected = try MPStorageCodec.decode(try #require(oracle.documentJSON))
        #expect(message.document == expected)
        #expect(message.document.data.count == 1)
    }

    @Test("R60a: the text handed to the codec is the stored JSON byte for byte, its numbers as written")
    func readKeepsTextExact() throws {
        let html = try Fixture.capture("R60a-mpstorage-thread-first-post")
        // Independent of the parser: the raw paragraph of `div#para<numreponse>`, entities decoded by hand (only `&#034;` occurs).
        let raw = try #require(html.firstMatch(of: #/<div id="para1980164061"><p>(.*?)<div style="clear: both;">/#)).output.1
        #expect(!raw.contains("&") || raw.contains("&#034;"))
        let stored = String(raw).replacing("&#034;", with: "\"")
        guard case .storage(let message) = try MPStoragePageParser.readDocument(in: html) else {
            Issue.record("R60a is the storage thread")
            return
        }
        #expect(message.text == stored)
        #expect(message.text.contains("\"lastUpdate\":1745779603553"))
    }

    @Test("R60a: the document is written back byte for byte as JSONEncoder wrote it before LOT-073's tokenizer")
    func writtenAsBefore() throws {
        guard case .storage(let message) = try MPStoragePageParser.readDocument(in: Fixture.capture("R60a-mpstorage-thread-first-post"))
        else {
            Issue.record("R60a is the storage thread")
            return
        }
        // Its numbers are integers, which a plain `JSONDecoder`/`JSONEncoder` round trip keeps: the reference for the bytes.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let plain = try JSONDecoder().decode(MPStorageDocument.self, from: Data(message.text.utf8))
        let reference = try #require(String(validating: try encoder.encode(plain), as: UTF8.self))
        #expect(try MPStorageCodec.encodeForWriting(message.document) == reference)
        #expect(plain == message.document)
    }

    @Test("R96b: another account's storage thread is legacy's \"not found\" and the parser's notAddressed (LOT-070 gate A)")
    func otherAccountsThreadFollowsOracle() throws {
        let oracle = try StorageOracle.load("R96b")
        #expect(!oracle.returned)
        #expect(oracle.documentJSON == nil)
        let html = try Fixture.capture("R96b-mpstorage-thread-other-account-not-addressed")
        #expect(try MPStoragePageParser.readDocument(in: html) == .notAddressed)
    }

    @Test("Every storage oracle of the LOT-004 map is read by a test of this suite (LOT-070 gate A)")
    func coversEveryStorageOracle() throws {
        let json = try Fixture.text("oracle-map", extension: "json", subdirectory: "Fixtures/LOT-004")
        let map = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: [String: Any]])
        let storage = map.filter { $0.value["kind"] as? String == "storage" }.keys
            .map { $0.replacing(".html", with: "").replacing(".json", with: "") }
        #expect(Set(storage) == Self.storageCases)
    }

    /// The storage oracles of `Fixtures/LOT-004` this suite compares: the four `find` cases, `R60a`, `R96b`.
    static let storageCases: Set = ["S-find-R13u1", "S-find-R13u1b", "S-find-R13a", "S-find-R333b", "R60a", "R96b"]

    @Test("RA5, HFR's \"pas destiné\" page, is the notAddressed result")
    func notAddressed() throws {
        let html = try Fixture.capture("RA5-mp-thread-after-delete-owner")
        #expect(html.contains("Ce message ne vous est pas destiné"))
        #expect(try MPStoragePageParser.readDocument(in: html) == .notAddressed)
    }

    @Test("Pages that are not the storage thread's first page throw, never give a document", arguments: [
        ("RA1-mp-thread-after-create", MPStoragePageError.notStorageThread),
        ("RU1-mp-thread-recipient-view", MPStoragePageError.notStorageThread),
        ("R20-topic-p1-anon", MPStoragePageError.notStorageThread),
        ("R22a-topic-middle-page-anon", MPStoragePageError.notFirstPage),
        ("R13a-mp-list", MPStoragePageError.noMessage),
        // A `.hop` notice that is not the "destiné" one ("Aucun sujet que vous avez lu n'est connu").
        ("R12-favourites-anon", MPStoragePageError.noMessage)
    ])
    func otherPagesThrow(_ name: String, _ expected: MPStoragePageError) throws {
        let html = try Fixture.capture(name)
        #expect(throws: expected) { try MPStoragePageParser.readDocument(in: html) }
        #expect(throws: expected) { try MPStoragePageParser.locateMessage(in: html) }
    }

    @Test("R60a: locate gives the oracle's numreponse and the toolbar edit link R60b was captured from")
    func locateMatchesOracle() throws {
        let oracle = try StorageOracle.load("R60a")
        let html = try Fixture.capture("R60a-mpstorage-thread-first-post")
        guard case .message(let numreponse, let editURL?) = try MPStoragePageParser.locateMessage(in: html) else {
            Issue.record("R60a is the storage thread, with an edit link")
            return
        }
        #expect(numreponse == Int(try #require(oracle.numreponse)))
        let link = try #require(URLComponents(url: editURL, resolvingAgainstBaseURL: false))
        #expect(link.path == "/message.php")
        #expect(link.queryItems?.first { $0.name == "post" }?.value == "3157083")
        #expect(link.queryItems?.first { $0.name == "numreponse" }?.value == String(numreponse))
    }

    @Test("Locate does not read the message text: a paragraph that is not JSON still has a location")
    func locateIgnoresText() throws {
        // Structural edge: R60a with its paragraph broken, as a stored block tag would render (not captured, #272).
        let html = try Fixture.capture("R60a-mpstorage-thread-first-post").replacing("{&#034;data&#034;:", with: "<b>x</b>:")
        #expect(throws: MPStoragePageError.invalidDocument) { try MPStoragePageParser.readDocument(in: html) }
        guard case .message = try MPStoragePageParser.locateMessage(in: html) else {
            Issue.record("expected a location")
            return
        }
    }

    @Test("RA5 is notAddressed for locate too")
    func locateNotAddressed() throws {
        let html = try Fixture.capture("RA5-mp-thread-after-delete-owner")
        #expect(try MPStoragePageParser.locateMessage(in: html) == .notAddressed)
    }
}

/// A LOT-004 `storage` oracle (`Fixtures/LOT-004/<case>.oracle.json`): the legacy `find` or page parse on one capture.
private struct StorageOracle {
    /// `returned` of `find`, or of the page parse.
    let returned: Bool
    let requestedURLs: [String]
    let postID: String?
    let numreponse: String?
    /// `state.dData` re-serialized: the legacy dictionary, so key order and number spelling are not the page's.
    let documentJSON: String?
    /// Capture names of the spec file's `responses` (`find` cases only).
    let responses: [String]

    static func load(_ caseID: String) throws -> StorageOracle {
        let directory = "Fixtures/LOT-004"
        let root = try object(Fixture.text("\(caseID).oracle", extension: "json", subdirectory: directory))
        #expect(root["kind"] as? String == "storage")
        let result = try #require(root["result"] as? [String: Any])
        let state = try #require(result["state"] as? [String: Any])
        let requests = (result["requests"] as? [[String: Any]]) ?? []
        var responses: [String] = []
        if result["op"] as? String == "find" {
            let spec = try object(Fixture.text(caseID, extension: "json", subdirectory: directory))
            responses = ((spec["responses"] as? [String]) ?? []).map {
                String($0.split(separator: "/").last ?? "").replacing(".html", with: "")
            }
        }
        let document = try state["dData"].flatMap { $0 is NSNull ? nil : $0 }.map {
            try #require(String(data: try JSONSerialization.data(withJSONObject: $0), encoding: .utf8))
        }
        return StorageOracle(
            returned: try #require((result["returned"] ?? (result["parse"] as? [String: Any])?["returned"]) as? Bool),
            requestedURLs: requests.compactMap { $0["url"] as? String },
            postID: state["sPostId"] as? String,
            numreponse: state["sNumRep"] as? String,
            documentJSON: document,
            responses: responses
        )
    }

    private static func object(_ text: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }
}
