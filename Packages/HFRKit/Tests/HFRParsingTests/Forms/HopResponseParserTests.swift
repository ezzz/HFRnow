// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRParsing

@Suite("Hop response classifier")
struct HopResponseParserTests {
    /// Captured write answers whose legacy classification the port keeps, except for the documented differences.
    static let oracleCases = [
        "W10", "W11", "W11x", "W12", "W13b", "W13c", "W13cx", "W14", "W14x", "W15",
        "W16a", "W16b", "W17a", "W17c", "W19", "W20a", "W20b", "W30", "W31", "W32", "W33",
        "W34", "W35", "W61", "W62", "W63"
    ]

    /// The group answers (#336, #507), whose oracles are in `M2-writes/`.
    static let rosterCases = ["W71", "W72", "W73", "W74", "W75", "W76", "W77", "W78"]

    /// The leading-newline create (#557), whose oracle is in `M2-misc/`.
    static let miscCases = ["W130"]

    /// Response oracles read by their own test: `W17b` (plain text, `badTokenIsRejected`).
    static let ownTestCases = ["W17b"]

    @Test("Differential: kind, message and anchor follow the legacy oracle", arguments: oracleCases + rosterCases + miscCases)
    func followsOracle(id: String) throws {
        let folder = Self.rosterCases.contains(id) ? "Fixtures/M2-writes"
            : Self.miscCases.contains(id) ? "Fixtures/M2-misc" : "Fixtures/LOT-004"
        let oracle = try HopResponseOracle.load(id, subdirectory: folder)
        let response = try HopResponseParser.classify(html: oracle.html)
        let legacyKind = try #require(oracle.legacy["classification"] as? String)
        // `loggedOut` refines the legacy "rejected" (W17c, difference 2 of the spec); nothing else changes kind.
        let expected: HopResponse.Kind = id == "W17c" ? .loggedOut : (legacyKind == "success" ? .success : .rejected)
        #expect(response.kind == expected)
        #expect(response.message == oracle.legacy["message"] as? String)
        guard response.kind == .success else {
            #expect(response.refreshURL == nil && response.refreshAnchor == nil)
            return
        }
        let legacyAnchor = try #require(oracle.legacy["anchor"] as? String)
        if oracle.flow == "delete" {
            // Legacy takes the deleted post from the request URL; the page carries no fragment (difference 3).
            #expect(response.refreshAnchor == nil)
        } else {
            #expect(response.refreshAnchor.map { "#" + $0 } ?? "" == legacyAnchor)
        }
    }

    @Test("W17b: the plain-text token refusal is a rejection, where legacy said success")
    func badTokenIsRejected() throws {
        let oracle = try HopResponseOracle.load("W17b")
        #expect(oracle.legacy["classification"] as? String == "success")
        #expect(oracle.legacy["hopFound"] as? Bool == false)
        let response = try HopResponseParser.classify(html: oracle.html)
        #expect(response.kind == .rejected)
        #expect(response.message == "Une erreur est survenue lors de l'envoi des données. Essayez de vider le cache de votre navigateur")
        #expect(response.refreshURL == nil)
    }

    @Test("W17c: a write sent without a session is loggedOut and keeps HFR's sentence")
    func loggedOut() throws {
        let response = try HopResponseParser.classify(html: Fixture.capture("W17c-mp-reply-logged-out-rejected"))
        #expect(response == HopResponse(kind: .loggedOut, message: "Désolé, vous devez être enregistré pour poster sur le forum"))
    }

    @Test("Flood refusals keep the sentence without the back link text")
    func floodMessageExcludesBackLink() throws {
        let reply = try HopResponseParser.classify(html: Fixture.capture("W20a-mp-reply-flood"))
        #expect(reply.kind == .rejected)
        #expect(reply.message == "Afin de prevenir les tentatives de flood, vous ne pouvez poster plus de 3 réponses consécutives"
            + " dans un intervalle de 10 minutes")
        let topic = try HopResponseParser.classify(html: Fixture.capture("W11x-mp-create-second-topic-flood"))
        #expect(topic.message?.hasSuffix("dans un intervalle de 60 minutes") == true)
    }

    @Test("Success resolves the refresh against the forum and keeps the fragment without #")
    func successRefresh() throws {
        let reply = try HopResponseParser.classify(html: Fixture.capture("W11-mp-reply-lf-legacy-success"))
        #expect(reply.refreshURL?.absoluteString == "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=prive&post=3207033&page=1&p=1"
            + "&sondage=0&owntopic=0&trash=&trash_post=&print=0&numreponse=0&quote_only=0&new=0&nojs=0#bas")
        #expect(reply.refreshAnchor == "bas")
        let edit = try HopResponseParser.classify(html: Fixture.capture("W15-mp-edit-success"))
        #expect(edit.refreshAnchor == "t1980875030")
        let create = try HopResponseParser.classify(html: Fixture.capture("W10-mp-create-crlf-success"))
        #expect(create.refreshURL?.path == "/forum1.php")
        #expect(create.refreshAnchor == nil)
    }

    @Test("Public topic writes: the reply refreshes to page 1, the edit to the post, the delete without slug or anchor")
    func publicRefresh() throws {
        let base = "https://forum.hardware.fr/hfr/Discussions/Sports/"
        let reply = try HopResponseParser.classify(html: Fixture.capture("W30-public-reply-success"))
        #expect(reply.refreshURL?.absoluteString == base + "muscu-gringalets-sujet_6510_1.htm#bas")
        let edit = try HopResponseParser.classify(html: Fixture.capture("W31-public-edit-success"))
        #expect(edit.refreshURL?.absoluteString == base + "muscu-gringalets-sujet_6510_30.htm#t75493617")
        let delete = try HopResponseParser.classify(html: Fixture.capture("W32-public-delete-post-success"))
        #expect(delete.refreshURL?.absoluteString == base + "sujet_6510_30.htm")
        #expect(delete.refreshAnchor == nil)
    }

    /// A captured GET write: file, sentence, refresh path (nil when the capture is not asserted on it).
    struct GetWrite: Sendable {
        let name: String
        let message: String
        let path: String?
    }

    @Test("GET writes (mark unread, flags) follow the same shape", arguments: [
        GetWrite(name: "W18-mp-mark-unread-success", message: "Le message a été marqué comme non lu avec succès",
                 path: "/forum1.php"),
        GetWrite(name: "P03a-addflag-success", message: "Favori positionné avec succès",
                 path: "/hfr/Discussions/Cuisine/liste_sujet-1.htm"),
        GetWrite(name: "P03b-addflag-again", message: "Favori positionné avec succès",
                 path: "/hfr/Discussions/Cuisine/liste_sujet-1.htm"),
        GetWrite(name: "P03d-delflag-favourite-success", message: "Drapeau effacé avec succès", path: nil)
    ])
    func getWrites(write: GetWrite) throws {
        let response = try HopResponseParser.classify(html: Fixture.capture(write.name))
        #expect(response.kind == .success)
        #expect(response.message == write.message)
        if let path = write.path { #expect(response.refreshURL?.path == path) }
        #expect(response.refreshURL?.host() == "forum.hardware.fr")
    }

    @Test("A read page with a .hop message is never a success (not a write answer: no refresh)", arguments: [
        ["R12-favourites-anon", "Aucun sujet que vous avez lu n'est connu"],
        ["RA5-mp-thread-after-delete-owner", "Ce message ne vous est pas destiné, désolé"]
    ])
    func readPagesAreNotSuccess(case pair: [String]) throws {
        let response = try HopResponseParser.classify(html: Fixture.capture(pair[0]))
        #expect(response == HopResponse(kind: .rejected, message: pair[1]))
    }

    /// Pages that refresh and carry a `.hop` sentence but are not write confirmations.
    static let refreshingNonWrites = [
        "W01-login-failure", "W01b-login-success-user1", "W03-login-success", "R08-1-list-cat13-owntopic1-empty",
        "R08-3-list-cat13-owntopic3-empty", "R50a-search-post-waiting-page"
    ]

    @Test("Refresh plus a .hop sentence is not a confirmation: login, empty list, search wait are never success",
          arguments: refreshingNonWrites)
    func refreshingPagesAreNotSuccess(name: String) throws {
        #expect(try HopResponseParser.classify(html: Fixture.capture(name)).kind != .success)
    }

    /// Every capture whose classification is success, under `.write`: the write confirmations and nothing else.
    static let writeConfirmations: Set<String> = [
        "W10-mp-create-crlf-success", "W11-mp-reply-lf-legacy-success", "W12-mp-reply-nonbmp-success",
        "W13b-mp-reply-browser-semantics-success", "W13c-mp-reply-recipient-success", "W14-mp-reply-multiquote-success",
        "W15-mp-edit-success", "W16a-mp-delete-post-success", "W16b-mp-delete-post-again", "W19-mp-delete-first-post-success",
        "W18-mp-mark-unread-success", "P03a-addflag-success", "P03b-addflag-again", "P03d-delflag-favourite-success",
        "P03h-manageaction-delflags-browser-one-of-two", "P03j-manageaction-delflags-legacy-body",
        "P03l-manageaction-delflags-browser-three-rows", "P03n-delflag-owntopic0-success", "P03o-delflag-again",
        "P03p-delflag-owntopic1-success",
        // Logged out, HFR answers the same bytes as P03a (HFR-PROTOCOL §6c LOT-051): the page cannot tell.
        "P03q-addflag-logged-out",
        "W30-public-reply-success", "W31-public-edit-success", "W32-public-delete-post-success",
        "W34-public-first-post-edit-success", "W35-public-first-post-restore-success",
        "W40-public-new-topic-success", "W41-public-first-post-edit-add-poll-success",
        "W49-public-first-post-delete-topic-success",
        "W61-mp-create-bbcode-success", "W62-mp-reply-bmp-emoji-success", "W63-mp-reply-multiquote-cookie-deleted",
        // The MP thread delete (manageaction.php, LOT-094): a link-less `.hop` "Action effectuée avec succès".
        "W64-mp-thread-delete-owner-success", "W65-mp-thread-delete-recipient-success",
        // Group MP create (#336).
        "W70-mp-create-group-success",
        // Group roster edits (#507): the owner's replies (unchanged, one member removed or added, empty `newdest`), a member's
        // reply with an unserved `newdest`, the new group of three. `W76` (unknown pseudo) is a refusal, so it is not here.
        "W71-mp-group-reply-roster-unchanged-old-thread", "W72-mp-group-reply-remove-member-to-two-person",
        "W73-mp-create-group-three-recipients-success", "W74-mp-group-reply-remove-member-success",
        "W75-mp-group-reply-add-member-success", "W77-mp-group-reply-empty-newdest-success",
        "W78-mp-group-reply-member-unserved-newdest-success",
        // New MP whose body starts with a line break (#130), and the sender's delete of its unread thread (W64's body).
        "W130-mp-create-leading-newline-success", "W131-mp-thread-delete-owner-unread-recipient-success",
        // New MP and two replies on a conversation the recipient never opened (#567).
        "W138-mp-create-unread-conversation-success", "W139-mp-reply-unread-conversation-success",
        "W140-mp-reply-unread-conversation-second-success",
        // Two new MPs and two replies around older rows of the MP list (#610).
        "W610a-mp-create-thread-a-success", "W610b-mp-create-thread-b-success", "W610c-mp-reply-older-row-success",
        "W610d-mp-reply-by-non-creator-success",
        // A four-member group MP, a new MP and a member's group reply (#610 scope 2).
        "W610e-mp-create-group-four-members-success", "W610f-mp-create-thread-c-success", "W610g-mp-group-reply-by-member-success",
        // MPStorage creation and write (#440): the ordinary new-MP and edit successes. `W440c` (another account's message) is a refusal.
        "W440a-mpstorage-create-success", "W440b-mpstorage-write-unchanged-success",
        // A new MP from another member with the MPStorage subject (#1203): the ordinary new-MP success.
        "W1203-mp-create-storage-subject-success"
        // Not here although HFR accepted them: W42 (poll vote, no "avec succès") is a success under `.pollVote` only
        // (`HopResponsePollVoteTests`); W46 (moderator alert, back link and no refresh) under `.alertSubmit` only
        // (`HopResponseAlertTests`).
    ]

    @Test("Sweep: across the whole capture corpus only the write confirmations classify as success")
    func corpusSweep() throws {
        let url = try #require(Bundle.module.url(forResource: "captures", withExtension: nil, subdirectory: "Fixtures"))
        let names = try FileManager.default.contentsOfDirectory(atPath: url.path)
            .filter { $0.hasSuffix(".html") }.map { String($0.dropLast(5)) }
        #expect(names.count > 50)
        var successes: Set<String> = []
        for name in names where try HopResponseParser.classify(html: Fixture.capture(name)).kind == .success {
            successes.insert(name)
        }
        #expect(successes == Self.writeConfirmations)
    }

    @Test("A sentence split by a nested element is read whole: the logged-out marker inside <b> still counts")
    func nestedSentence() throws {
        let html = page(hop: "Désolé, vous devez <b>être enregistré</b> pour poster <a href=\"/\">Retour</a>")
        let response = try HopResponseParser.classify(html: html)
        #expect(response == HopResponse(kind: .loggedOut, message: "Désolé, vous devez être enregistré pour poster"))
    }

    @Test("Inline markup does not split a word: enre<b>gistré</b> is still the logged-out marker")
    func splitWord() throws {
        let html = page(hop: "Désolé, vous devez être enre<b>gistré</b> pour poster <a href=\"/\">Retour</a>")
        #expect(try HopResponseParser.classify(html: html).kind == .loggedOut)
        let broken = page(hop: "Désolé, vous devez être enre<br>gistré <a href=\"/\">Retour</a>")
        #expect(try HopResponseParser.classify(html: broken).kind == .rejected)
    }

    /// Derived from the captured W10 sentence "Votre message a été posté avec succès !" by one negation (not captured).
    @Test("A negated sentence containing 'avec succès' is not a confirmation (derived from W10)", arguments: [
        "Votre message n'a pas été posté avec succès !", "Votre message ne a pas été posté avec succès !",
        "Erreur : Votre message a été posté avec succès ?", "Aucun message n'a été posté avec succès !",
        "Impossible : Votre message a été posté avec succès"
    ])
    func negatedSentence(sentence: String) throws {
        let response = try HopResponseParser.classify(html: page(head: refresh, hop: sentence))
        #expect(response.kind == .unrecognized)
        #expect(response.refreshURL == nil)
    }

    @Test("A page without .hop (the edit form R44) is unrecognized")
    func formPageIsUnrecognized() throws {
        let response = try HopResponseParser.classify(html: Fixture.capture("R44-mp-edit-form-other-account-message"))
        #expect(response == HopResponse(kind: .unrecognized))
    }

    @Test("Alert prepare: the form page (R46) is not 'already alerted'")
    func alertFormIsNotAlreadyAlerted() throws {
        let response = try HopResponseParser.classify(html: Fixture.capture("R46-modo-alert-form"), context: .alertPrepare)
        #expect(response == HopResponse(kind: .unrecognized))
    }

    // MARK: - Shapes no capture shows (derived from the legacy rules, labelled in the spec as pending capture)

    private func page(head: String = "", hop: String) -> String {
        "<html><head>\(head)</head><body><div class=\"mesdiscussions\"><div class=\"hop\">\(hop)</div></div></body></html>"
    }

    private let refresh = "<meta http-equiv=\"Refresh\" content=\"1; url=/forum1.php?config=hfr.inc&amp;cat=13\" />"

    @Test("Alert prepare: a .hop with a link or an input is 'already alerted' (legacy rule, text not captured)")
    func alreadyAlerted() throws {
        let link = page(hop: "Placeholder alert page text <a href=\"javascript:history.back(1)\">Retour</a>")
        let response = try HopResponseParser.classify(html: link, context: .alertPrepare)
        #expect(response == HopResponse(kind: .alreadyAlerted, message: "Placeholder alert page text"))
        let input = page(hop: "x <input type=\"submit\" value=\"Retour\">")
        #expect(try HopResponseParser.classify(html: input, context: .alertPrepare).kind == .alreadyAlerted)
        // The same shape in a submitted write is a refusal.
        #expect(try HopResponseParser.classify(html: link, context: .write).kind == .rejected)
    }

    @Test("Alert prepare never reports success")
    func alertPrepareNeverSucceeds() throws {
        let html = page(head: refresh, hop: "Placeholder text")
        #expect(try HopResponseParser.classify(html: html, context: .alertPrepare).kind == .unrecognized)
    }

    @Test("A .hop without refresh is not confirmed")
    func hopWithoutRefresh() throws {
        let response = try HopResponseParser.classify(html: page(hop: "Votre message a été posté avec succès !"))
        #expect(response == HopResponse(kind: .unrecognized, message: "Votre message a été posté avec succès !"))
    }

    @Test("A refresh without .hop is not confirmed")
    func refreshWithoutHop() throws {
        let html = "<html><head>\(refresh)</head><body>ok</body></html>"
        #expect(try HopResponseParser.classify(html: html) == HopResponse(kind: .unrecognized))
    }

    @Test("A refresh next to a .hop link is a refusal (legacy rule, difference from the live service)")
    func refreshWithLinkIsRejected() throws {
        let html = page(head: refresh, hop: "Refusé <a href=\"/\">Retour</a>")
        let response = try HopResponseParser.classify(html: html)
        #expect(response == HopResponse(kind: .rejected, message: "Refusé"))
    }

    @Test("A refresh that leaves the forum is not a confirmation", arguments: [
        "https://evil.example/forum1.php", "//evil.example/x", "http://forum.hardware.fr:80/forum1.php", "javascript:alert(1)",
        "https://forum.hardware.fr:8443/forum1.php"
    ])
    func offForumRefresh(target: String) throws {
        let head = "<meta http-equiv=\"refresh\" content=\"1; url=\(target)\">"
        let response = try HopResponseParser.classify(html: page(head: head, hop: "Votre message a été posté avec succès !"))
        #expect(response.kind == .unrecognized)
        #expect(response.refreshURL == nil)
    }

    @Test("A relative refresh is resolved against the request URL")
    func relativeAgainstRequest() throws {
        let head = "<meta http-equiv=\"refresh\" content=\"1; url=forum2.php?post=1#t5\">"
        let request = try #require(URL(string: "https://forum.hardware.fr/user/nonlu.php?post=1"))
        let response = try HopResponseParser.classify(html: page(head: head, hop: "ok avec succès"), requestURL: request)
        #expect(response.refreshURL?.absoluteString == "https://forum.hardware.fr/user/forum2.php?post=1#t5")
        #expect(response.refreshAnchor == "t5")
    }

    @Test("Empty and unrelated bodies are unrecognized, never success", arguments: ["", "   ", "<html></html>", "OK", "Erreur"])
    func emptyBodies(html: String) throws {
        #expect(try HopResponseParser.classify(html: html).kind == .unrecognized)
    }

    @Test("An empty .hop has no message and is not a success")
    func emptyHop() throws {
        let response = try HopResponseParser.classify(html: page(head: refresh, hop: ""))
        #expect(response == HopResponse(kind: .unrecognized))
    }
}

/// LOT-070 gate A: no write-answer oracle lands without a comparison.
@Suite("Hop response oracle coverage")
struct HopResponseOracleCoverageTests {
    @Test("The case lists cover every response oracle of the maps (LOT-070 gate A)")
    func casesCoverEveryResponseOracle() throws {
        var mapped = Set<String>()
        for folder in ["LOT-004", "M2-writes", "M2-misc"] {
            // LOT-004's `find` entries have no `path`, so the map is read untyped.
            let json = try Fixture.text("oracle-map", extension: "json", subdirectory: "Fixtures/\(folder)")
            let map = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: [String: Any]])
            mapped.formUnion(map.filter { $0.value["kind"] as? String == "response" }.keys.map { $0.replacing(".html", with: "") })
        }
        #expect(mapped == Set(HopResponseParserTests.oracleCases + HopResponseParserTests.rosterCases + HopResponseParserTests.miscCases
            + HopResponseParserTests.ownTestCases))
    }
}
