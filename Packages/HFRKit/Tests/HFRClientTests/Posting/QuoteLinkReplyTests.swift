// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
import Testing
@testable import HFRClient

/// #2031: a filtered post has no answer form, so its quote is posted through the quote link itself, as legacy (`submitURL: topicAnswerURL
/// ?? url`, `MessagesView.swift:4279-4283`, `ReplyService.swift:144-216` @ 87fe0d1c). `R41a` is what HFR serves there.
@Suite("Reply through a quote link")
struct QuoteLinkReplyTests {
    private static let text = "[quotemsg=2666649,1,910001]Pizza[/quotemsg]\nMerci"

    private static func run(
        _ answer: Result<HTTPResponse, NetworkError>?, form id: String = "R41a"
    ) async throws -> PostingHarness.Outcome {
        await PostingHarness.run(
            formPage: try PostingCapture.form(id), formURL: try PostingCapture.pageURL("R41a"), answer: answer
        ) { flow, form async throws(PostingError) in
            try await flow.reply(text, with: form)
        }
    }

    @Test("The form served there is posted once, to its own action, with its hidden fields and the text; HFR's sentence confirms it")
    func confirmed() async throws {
        let outcome = try await Self.run(try PostingCapture.answer("W30"))
        #expect(outcome.requests.map(\.method) == [.get, .post])
        #expect(outcome.requests.first?.url == (try PostingCapture.pageURL("R41a")))
        let post = try #require(outcome.post)
        #expect(post.url.absoluteString == "https://forum.hardware.fr/bddpost.php?config=hfr.inc")
        #expect(post.redirectPolicy == .doNotFollow)
        let sent = PostingHarness.pairs(of: try #require(outcome.body))
        func value(_ name: String) -> [String] { sent.filter { $0.name == name }.map(\.value) }
        #expect(value("cat") == ["13"] && value("post") == ["28563"] && value("numrep") == ["2666649"])
        #expect(value("hash_check").count == 1 && value("hash_check") != [""])
        #expect(value("content_form").map { $0.replacing("\r\n", with: "\n") } == [Self.text], "the member's text, not HFR's prefill")
        #expect(try outcome.result.get().message == "Votre réponse a été postée avec succès !")
    }

    @Test("Logged out, nothing is posted")
    func loggedOut() async throws {
        let outcome = try await Self.run(nil, form: "R40b")
        #expect(outcome.error == .notLoggedIn)
        #expect(outcome.post == nil)
    }

    @Test("An answer that is not HFR's sentence is never a success, and nothing is sent again")
    func unconfirmed() async throws {
        let outcome = try await Self.run(.failure(.timedOut))
        #expect(outcome.error == .unconfirmed(.transport(.timedOut)))
        #expect(outcome.requests.map(\.method) == [.get, .post])
        let refused = try await Self.run(try PostingCapture.answer("W20a"))
        #expect(refused.error != nil)
        #expect(refused.requests.map(\.method) == [.get, .post])
    }
}
