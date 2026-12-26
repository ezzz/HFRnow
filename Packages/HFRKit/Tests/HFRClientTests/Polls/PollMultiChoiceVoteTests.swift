// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
@testable import HFRNetwork
import HFRParsing
import Testing
@testable import HFRClient

/// #2018: a multi-choice vote sends the form's fields and one `reponseK=1` per chosen answer (legacy `PollData.swift:63-70` @ 87fe0d1c),
/// through the vote's own gate, once.
///
/// The form is `R111a`, captured logged out. The logged-in one is assumed to be the same with its token filled, as `R32a` and `R32b`
/// differ. HFR's answer to such a vote is not captured: `W42`'s page, refreshing to this topic, stands for it.
extension PollVoteFlowTests {
    static let multiChoicePage = "R111a-poll-multi-choice-vote-form-anon"
    static let multiChoiceTopic = TopicID(category: .forum(13), topic: 51_522)
    /// The fields before the answers, as in `W42` and `W684`.
    static let multiChoiceFields = "hash_check=REDACTED&cat=13&p=1&page=1&sondage=1&owntopic=0&subcat=433&numeropost=51522"
        + "&hash_check=REDACTED"

    /// The poll of `R111a` with the token a logged-in page prints, limited to `maxChoices`.
    static func multiChoicePoll(maxChoices: Int = 7) throws -> Poll {
        var poll = try poll(multiChoicePage)
        guard case .votable(let options, var fields) = poll.kind else { throw Capture.Missing(name: "votable R111a") }
        fields["hash_check"] = token
        poll.kind = .votable(options: options, hiddenFields: fields)
        poll.maxChoices = maxChoices
        return poll
    }

    /// `W42`'s answer, refreshing to the topic of `R111a`.
    static func multiChoiceConfirmation() throws -> Result<HTTPResponse, NetworkError> {
        let page = try Capture.page("W42-poll-vote-success")
        let moved = page.replacing("/hfr/Programmation/iOS/sujet_9900002_1.htm", with: "/hfr/Discussions/Viepratique/sujet_51522_1.htm")
        guard moved != page else { throw Capture.Missing(name: "refresh in W42") }
        var response = try Capture.response("W42-poll-vote-success", url: PollVoteFlow.voteURL)
        response.body = Data(moved.utf8)
        return .success(response)
    }

    static func submit(_ action: PollVoteForm.Action, of poll: Poll, in session: ScriptedFlagSession) async
        -> Result<PollVoteResult, PollVoteError> {
        await result { try await PollVoteFlow().submit(action, of: poll, through: session, after: { .valid }) }
    }

    static func body(of request: HTTPRequest?) -> String? {
        request?.body.flatMap { String(bytes: $0, encoding: .utf8) }
    }

    @Test("Three answers are three reponseK=1, in the form's order, between the form's fields and « Voter », sent once")
    func multiChoiceVote() async throws {
        let session = ScriptedFlagSession([try Self.multiChoiceConfirmation()], hashCheck: Self.token)
        let result = await Self.submit(.vote([6, 1, 3]), of: try Self.multiChoicePoll(maxChoices: 3), in: session)
        let requests = await session.requests
        #expect(requests.count == 1)
        #expect(requests.first?.url == PollVoteFlow.voteURL)
        #expect(requests.first?.redirectPolicy == .doNotFollow)
        #expect(
            Self.body(of: requests.first)
                == Self.multiChoiceFields + "&reponse1=1&reponse3=1&reponse6=1&sondage_submit=Voter"
        )
        let confirmed = try result.get()
        #expect(confirmed.topic == Self.multiChoiceTopic)
        #expect(confirmed.choices == [1, 3, 6])
        #expect(confirmed.choice == nil)
    }

    @Test("One answer of a multi-choice poll is its own field too, never the single-choice reponse")
    func oneAnswerOfAMultiChoicePoll() async throws {
        let session = ScriptedFlagSession([try Self.multiChoiceConfirmation()], hashCheck: Self.token)
        let result = await Self.submit(.vote([2]), of: try Self.multiChoicePoll(), in: session)
        #expect(Self.body(of: await session.requests.first) == Self.multiChoiceFields + "&reponse2=1&sondage_submit=Voter")
        #expect(try result.get().choice == 2)
    }

    @Test("« Voir les résultats » of a multi-choice poll sends no answer")
    func multiChoiceViewResults() async throws {
        let session = ScriptedFlagSession([try Self.multiChoiceConfirmation()], hashCheck: Self.token)
        let result = await Self.submit(.viewResults, of: try Self.multiChoicePoll(), in: session)
        let requests = await session.requests
        #expect(requests.count == 1)
        #expect(Self.body(of: requests.first) == Self.multiChoiceFields + "&sondage_submit=Voir+les+r%C3%A9sultats")
        #expect(try result.get().choices.isEmpty)
    }

    @Test("No answer, more answers than the poll allows, or one it has not: nothing is sent", arguments: [
        [], [1, 2, 3], [1, 8], [0]
    ] as [Set<Int>])
    func invalidChoices(choices: Set<Int>) async throws {
        let session = ScriptedFlagSession([try Self.multiChoiceConfirmation()], hashCheck: Self.token)
        let result = await Self.submit(.vote(choices), of: try Self.multiChoicePoll(maxChoices: 2), in: session)
        #expect(result == .failure(.invalidChoice))
        #expect(await session.requests.isEmpty)
    }

    @Test("Two answers of a single-choice poll are refused: nothing is sent")
    func twoAnswersOfASingleChoicePoll() async throws {
        let session = ScriptedFlagSession([try Self.answer("W42")], hashCheck: Self.token)
        let result = await Self.submit(.vote([1, 2]), of: try Self.poll("R83-public-own-topic-poll-form-logged-in"), in: session)
        #expect(result == .failure(.invalidChoice))
        #expect(await session.requests.isEmpty)
    }

    @Test("A checkbox named otherwise than reponse and its position is not the captured form: nothing is sent")
    func otherMultiChoiceForm() async throws {
        for name in ["reponse", "reponse3", "choix2"] {
            var poll = try Self.multiChoicePoll()
            guard case .votable(var options, let fields) = poll.kind else { throw Capture.Missing(name: "votable R111a") }
            options[1].fieldName = name
            poll.kind = .votable(options: options, hiddenFields: fields)
            let session = ScriptedFlagSession([try Self.multiChoiceConfirmation()], hashCheck: Self.token)
            #expect(await Self.submit(.vote([1]), of: poll, in: session) == .failure(.unsupportedPoll), "\(name)")
            #expect(await session.requests.isEmpty)
        }
    }

    @Test("An answer that is not HFR's known confirmation is unconfirmed, and the vote is not sent again")
    func multiChoiceUnconfirmed() async throws {
        let unknown = HTTPResponse(statusCode: 200, url: PollVoteFlow.voteURL, body: Data("<html><body>?</body></html>".utf8))
        for (answer, expected) in [
            (Result<HTTPResponse, NetworkError>.success(unknown), PollVoteUncertainty.unrecognizedAnswer(message: nil)),
            (.failure(.timedOut), .transport(.timedOut))
        ] {
            let session = ScriptedFlagSession([answer, try Self.multiChoiceConfirmation()], hashCheck: Self.token)
            let result = await Self.submit(.vote([1, 2]), of: try Self.multiChoicePoll(), in: session)
            #expect(result == .failure(.unconfirmed(expected)))
            #expect(await session.requests.count == 1)
        }
    }

    @Test("The public entry point checks the session first: a session that never logged in sends nothing")
    func multiChoiceEntryPointIsGated() async throws {
        // This session may only contact the loopback host: whatever it is asked, nothing can reach HFR.
        let session = HFRSession(
            cookies: [], hashCheck: Self.token, now: now, configuration: .ephemeral, hosts: .exactHost("127.0.0.1")
        )
        let poll = try Self.multiChoicePoll()
        await #expect(throws: PollVoteError.sessionNotConfirmed(.expired(.noIdentityCookie))) {
            try await PollVoteFlow().vote([1, 2], in: poll, session: session)
        }
    }
}
