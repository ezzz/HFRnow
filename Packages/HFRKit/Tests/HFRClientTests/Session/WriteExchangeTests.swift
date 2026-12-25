// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
import HFRParsing
import Testing
@testable import HFRClient

/// #1544 (family E1 of #836): the one reading of HFR's answer to a write, the one fenced send and the one session gate,
/// shared by flags, MP delete, vote, roster, posting and the moderator alert. Every answer here is a capture; no request
/// reaches HFR (the sessions are scripted, LESSONS 56).
@Suite("Write exchange: one answer classifier, one send, one gate")
struct WriteExchangeTests {
    private static let writeURL = URL(string: "https://forum.hardware.fr/bddpost.php?config=hfr.inc") ?? Capture.profilePage1

    private static func answer(_ file: String, status: Int = 200, headers: [String: String] = [:]) throws -> HTTPResponse {
        HTTPResponse(
            statusCode: status, headers: HTTPHeaders(headers.merging(["Content-Type": "text/html; charset=utf-8"]) { old, _ in old }),
            url: writeURL, body: Data(try Capture.page(file).utf8)
        )
    }

    // MARK: - The classifier, per context, over the write captures

    @Test("A confirmation keeps HFR's sentence and its refresh", arguments: [
        ("W15-mp-edit-success", HopResponseParser.Context.write, "Votre message a été édité avec succès !"),
        ("W30-public-reply-success", .write, "Votre réponse a été postée avec succès !"),
        ("P03a-addflag-success", .write, "Favori positionné avec succès"),
        ("W64-mp-thread-delete-owner-success", .write, "Action effectuée avec succès"),
        ("W42-poll-vote-success", .pollVote, "Votre vote a bien été pris en compte !")
    ])
    func confirmations(file: String, context: HopResponseParser.Context, sentence: String) throws {
        let answer = WriteAnswer.classify(try Self.answer(file), context: context, requestURL: Self.writeURL)
        guard case .confirmed(let confirmation) = answer else {
            Issue.record("expected a confirmation, got \(answer)")
            return
        }
        #expect(confirmation.message == sentence)
        #expect(confirmation.refreshURL != nil)
    }

    @Test("W46: the alert's confirmation has a back link and no refresh")
    func alertConfirmation() throws {
        let answer = WriteAnswer.classify(
            try Self.answer("W46-modo-alert-success"), context: .alertSubmit, requestURL: Self.writeURL
        )
        #expect(answer == .confirmed(
            WriteConfirmation(message: "Un message a été envoyé avec succès aux modérateurs", refreshURL: nil, refreshAnchor: nil)
        ))
    }

    @Test("HFR's logged-out sentences", arguments: [
        ("W17c-mp-reply-logged-out-rejected", HopResponseParser.Context.write),
        ("W47-modo-alert-logged-out-rejected", .alertSubmit)
    ])
    func loggedOut(file: String, context: HopResponseParser.Context) throws {
        #expect(WriteAnswer.classify(try Self.answer(file), context: context, requestURL: Self.writeURL) == .loggedOut)
    }

    @Test("HFR's refusals keep its sentence", arguments: [
        ("W17b-mp-reply-bad-token-rejected", HopResponseParser.Context.write),
        ("W20a-mp-reply-flood", .write),
        ("W64x-mp-thread-delete-bad-token-rejected", .write),
        ("W43-poll-vote-already-voted", .pollVote)
    ])
    func refusals(file: String, context: HopResponseParser.Context) throws {
        let answer = WriteAnswer.classify(try Self.answer(file), context: context, requestURL: Self.writeURL)
        guard case .rejected(let message?) = answer else {
            Issue.record("expected a refusal with a sentence, got \(answer)")
            return
        }
        #expect(!message.isEmpty)
    }

    @Test("A page that is neither, or another context's confirmation, is unconfirmed with its sentence", arguments: [
        ("W30-public-reply-success", HopResponseParser.Context.pollVote, "Votre réponse a été postée avec succès !" as String?),
        ("W42-poll-vote-success", .write, "Votre vote a bien été pris en compte !"),
        ("R83-public-own-topic-poll-form-logged-in", .pollVote, nil)
    ])
    func unrecognized(file: String, context: HopResponseParser.Context, sentence: String?) throws {
        let answer = WriteAnswer.classify(try Self.answer(file), context: context, requestURL: Self.writeURL)
        #expect(answer == .unconfirmed(.unrecognizedAnswer(message: sentence)))
    }

    /// Drift 1 of #1544: posting read a redirect's body as HFR's answer; every other write already refused it.
    @Test("A redirect is never HFR's answer, even with a confirmation for its body", arguments: [
        HopResponseParser.Context.write, .pollVote, .alertSubmit
    ])
    func redirect(context: HopResponseParser.Context) throws {
        let file = switch context {
        case .pollVote: "W42-poll-vote-success"
        case .alertSubmit: "W46-modo-alert-success"
        case .write, .alertPrepare: "W30-public-reply-success"
        }
        let moved = try Self.answer(file, status: 302, headers: ["Location": "/"])
        #expect(WriteAnswer.classify(moved, context: context, requestURL: Self.writeURL) == .unconfirmed(.unrecognizedAnswer(message: nil)))
    }

    @Test("Reading a logged-out answer drops the session's confirmed check; any other answer keeps it", arguments: [
        ("W17c-mp-reply-logged-out-rejected", 1), ("W20a-mp-reply-flood", 0), ("W30-public-reply-success", 0)
    ])
    func loggedOutDropsTheCheck(file: String, cleared: Int) async throws {
        let session = ScriptedFlagSession([])
        _ = await WriteAnswer.read(try Self.answer(file), context: .write, requestURL: Self.writeURL, in: session)
        #expect(await session.clearedChecks == cleared)
    }

    // MARK: - Posting through the shared classifier

    /// Drift 1 of #1544, end to end: a 302 to the reply POST whose body is the reply confirmation (`W30`) was a success.
    @Test("Posting: a redirect carrying a confirmation body is unconfirmed")
    func postingRedirectWithConfirmationBody() async throws {
        let moved = try Self.answer("W30-public-reply-success", status: 302, headers: ["Location": "/"])
        let outcome = await PostingHarness.run(
            formPage: try PostingCapture.form("R47b"), formURL: try PostingCapture.pageURL("R47b"), answer: .success(moved)
        ) { flow, form async throws(PostingError) in
            try await flow.reply("a reply", with: form)
        }
        #expect(outcome.error == .unconfirmed(.unrecognizedAnswer(message: nil)))
        #expect(outcome.requests.count == 2)
    }

    /// #1521's write part: every write reads HFR's answer through `WriteAnswer.read`, fenced paths included.
    @Test("A logged-out answer to a flag, an MP delete or a vote drops the confirmed check", arguments: ["flag", "list", "mp", "vote"])
    func everyWriteDropsTheCheckOnLoggedOut(write: String) async throws {
        let session = ScriptedFlagSession(
            [.success(try Self.answer("W17c-mp-reply-logged-out-rejected"))], hashCheck: "fake-token"
        )
        let seed = await session.hashCheckSeed()
        switch write {
        case "flag":
            let link = try #require(try FlagCapture.links(in: "R21-topic-p1-logged-in", path: "/user/addflag.php").first)
            await #expect(throws: TopicFlagError.notLoggedIn) {
                try await TopicFlagFlow().follow(.addFavorite, link: link, through: session, since: seed)
            }
        case "list":
            await #expect(throws: TopicFlagError.notLoggedIn) {
                try await TopicFlagFlow().removeFavoriteFromList(
                    TopicID(category: .forum(13), topic: 1), through: session, since: seed
                )
            }
        case "mp":
            await #expect(throws: MPThreadDeleteError.notLoggedIn) {
                try await DeletePrivateMessageFlow().send(
                    TopicID(category: .privateMessages, topic: 1), through: session, since: seed
                )
            }
        default:
            let form = try PollVoteForm(poll: PollVoteFlowTests.poll("R83-public-own-topic-poll-form-logged-in"), choice: 1)
            await #expect(throws: PollVoteError.notLoggedIn) {
                try await PollVoteFlow().vote(form, through: session, since: seed)
            }
        }
        #expect(await session.requests.count == 1)
        #expect(await session.clearedChecks == 1)
    }

    // MARK: - The gate

    @Test("The gate refuses a session with no identity after a valid check (drift 5: the vote's gate)")
    func voteGateNeedsAnIdentity() async throws {
        let poll = try PollVoteFlowTests.poll("R83-public-own-topic-poll-form-logged-in")
        let session = ScriptedFlagSession(
            [.success(try Capture.response("W42-poll-vote-success", url: PollVoteFlow.voteURL))], hashCheck: "fake-token", identity: nil
        )
        let result: Result<PollVoteResult, PollVoteError>
        do throws(PollVoteError) {
            result = .success(try await PollVoteFlow().vote(1, in: poll, through: session, after: { .valid }))
        } catch {
            result = .failure(error)
        }
        #expect(result == .failure(.loginChanged))
        #expect(await session.requests.isEmpty)
    }

    /// LESSONS 50: the cancellation runs in a child task, whose value is awaited.
    /// The cancellation wins over the gate's own refusals: a session with no identity, cancelled during its check, is a
    /// cancellation, not `loginChanged`.
    @Test("A write cancelled during its session check sends nothing and is a plain cancellation")
    func cancelledDuringTheCheck() async throws {
        let poll = try PollVoteFlowTests.poll("R83-public-own-topic-poll-form-logged-in")
        let session = ScriptedFlagSession(
            [.success(try Capture.response("W42-poll-vote-success", url: PollVoteFlow.voteURL))], hashCheck: "fake-token",
            identity: nil
        )
        let result = await Task { () -> Result<PollVoteResult, PollVoteError> in
            do throws(PollVoteError) {
                return .success(try await PollVoteFlow().vote(1, in: poll, through: session, after: {
                    withUnsafeCurrentTask { $0?.cancel() }
                    return .valid
                }))
            } catch {
                return .failure(error)
            }
        }.value
        #expect(result == .failure(.network(.cancelled)))
        #expect(await session.requests.isEmpty)
    }
}
