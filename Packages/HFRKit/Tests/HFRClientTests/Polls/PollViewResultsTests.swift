// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
@testable import HFRNetwork
import HFRParsing
import Testing
@testable import HFRClient

/// #684: « Voir les résultats » sends the voting form's second submit as `W684` sent it, through the vote's own session gate, once.
/// It forfeits the account's vote: every session here is scripted or may only contact the loopback host.
extension PollVoteFlowTests {
    /// The poll page before « Voir les résultats » (`R684a`), and the topic of `W684`.
    static let votablePage = "R684a-topic-poll-logged-in-not-voted-before-results"
    static let resultsTopic = TopicID(category: .forum(13), topic: 44_713)

    static func resultsAnswer() throws -> Result<HTTPResponse, NetworkError> {
        .success(try Capture.response("W684-poll-view-results-answer", url: PollVoteFlow.voteURL))
    }

    @Test("« Voir les résultats » on R684a is the request W684 sent, byte for byte, once, and HFR's answer confirms it")
    func viewResultsIsW684Request() async throws {
        let session = ScriptedFlagSession([try Self.resultsAnswer()], hashCheck: Self.token)
        let poll = try Self.poll(Self.votablePage)
        let result = await Self.result {
            try await PollVoteFlow().submit(.viewResults, of: poll, through: session, after: { .valid })
        }
        let requests = await session.requests
        let post = try #require(requests.first)
        #expect(requests.count == 1)
        #expect(post.method == .post)
        #expect(post.redirectPolicy == .doNotFollow)
        let meta = try Capture.meta("W684")
        #expect(post.url.absoluteString == meta.url)
        #expect(post.body.flatMap { String(bytes: $0, encoding: .utf8) } == meta.requestBody)
        let confirmed = try result.get()
        #expect(confirmed.topic == Self.resultsTopic)
        #expect(confirmed.choice == nil)
        #expect(confirmed.message == "Votre vote a bien été pris en compte !")
    }

    @Test("After it the page shows the results and has no form: the submit is refused and nothing is sent")
    func theResultsPageHasNoFormToSend() async throws {
        let poll = try Self.poll("R684b-topic-poll-after-view-results")
        guard case .results(let lines) = poll.kind else { throw Capture.Missing(name: "results in R684b") }
        #expect(!lines.isEmpty)
        let session = ScriptedFlagSession([try Self.resultsAnswer()], hashCheck: Self.token)
        let result = await Self.result {
            try await PollVoteFlow().submit(.viewResults, of: poll, through: session, after: { .valid })
        }
        #expect(result == .failure(.notVotable))
        #expect(await session.requests.isEmpty)
    }

    @Test("Without a confirmed session it is never sent")
    func viewResultsNeedsAConfirmedSession() async throws {
        let session = ScriptedFlagSession([try Self.resultsAnswer()], hashCheck: Self.token)
        let poll = try Self.poll(Self.votablePage)
        let health = SessionHealth.unconfirmed(.unrecognizedPage)
        let result = await Self.result {
            try await PollVoteFlow().submit(.viewResults, of: poll, through: session, after: { health })
        }
        #expect(result == .failure(.sessionNotConfirmed(health)))
        #expect(await session.requests.isEmpty)
    }

    @Test("The public entry point checks the session first: a session that never logged in sends nothing")
    func viewResultsEntryPointIsGated() async throws {
        // This session may only contact the loopback host: whatever it is asked, nothing can reach HFR.
        let session = HFRSession(
            cookies: [], hashCheck: Self.token, now: now, configuration: .ephemeral, hosts: .exactHost("127.0.0.1")
        )
        let poll = try Self.poll(Self.votablePage)
        await #expect(throws: PollVoteError.sessionNotConfirmed(.expired(.noIdentityCookie))) {
            try await PollVoteFlow().viewResults(of: poll, session: session)
        }
    }

    @Test("A failure after sending is unconfirmed, never sent again", arguments: [NetworkError.timedOut, .offline, .cancelled])
    func viewResultsFailureIsUnconfirmed(failure: NetworkError) async throws {
        let session = ScriptedFlagSession([.failure(failure), try Self.resultsAnswer()], hashCheck: Self.token)
        let poll = try Self.poll(Self.votablePage)
        let result = await Self.result {
            try await PollVoteFlow().submit(.viewResults, of: poll, through: session, after: { .valid })
        }
        #expect(result == .failure(.unconfirmed(.transport(failure))))
        #expect(await session.requests.count == 1)
    }

    @Test("The answers to a vote read the same: already voted, and another topic's confirmation is not this one's")
    func viewResultsOtherAnswers() async throws {
        let poll = try Self.poll(Self.votablePage)
        for (id, expected) in [
            ("W43", PollVoteError.alreadyVoted),
            ("W42", .unconfirmed(.unrecognizedAnswer(message: "Votre vote a bien été pris en compte !")))
        ] {
            let session = ScriptedFlagSession([try Self.answer(id)], hashCheck: Self.token)
            let result = await Self.result {
                try await PollVoteFlow().submit(.viewResults, of: poll, through: session, after: { .valid })
            }
            #expect(result == .failure(expected), "\(id)")
        }
    }
}
