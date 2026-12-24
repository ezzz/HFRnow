import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// Records the votes it is asked for: never a session, so nothing can leave the test.
@MainActor
private final class RecordingVoter: PollVoting {
    private(set) var votes: [Set<Int>] = []
    private(set) var resultsRequests = 0
    private let outcome: Result<PollVoteResult, PollVoteError>

    init(_ outcome: Result<PollVoteResult, PollVoteError>) { self.outcome = outcome }

    func vote(_ choices: Set<Int>, in poll: Poll) async throws(PollVoteError) -> PollVoteResult {
        votes.append(choices)
        return try outcome.get()
    }

    func viewResults(of poll: Poll) async throws(PollVoteError) -> PollVoteResult {
        resultsRequests += 1
        return try outcome.get()
    }
}

/// #2018: a multi-choice poll, as legacy (`PollView.swift:25-45, 225-258` @ 87fe0d1c).
@MainActor
struct PollMultiChoiceTests {
    private static let poll = Poll(
        question: "Q ?", maxChoices: 2,
        kind: .votable(
            options: (1...4).map { PollOption(id: $0, text: "R\($0)", fieldName: "reponse\($0)") }, hiddenFields: ["cat": "13"]
        )
    )
    private static let confirmation = PollVoteResult(
        topic: readerTopic, choices: [1, 3], message: "Votre vote a bien été pris en compte !",
        refreshURL: url("https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_1.htm")
    )

    private func make(_ voter: RecordingVoter?) -> PollModel { PollModel(poll: Self.poll, voter: voter, reload: {}) }

    @Test func anAnswerBeyondTheMaximumIsIgnored() {
        let model = make(RecordingVoter(.success(Self.confirmation)))
        #expect(model.offersVote)
        #expect(!model.canVote)
        model.toggle(1)
        model.toggle(3)
        #expect(model.selected == [1, 3])
        model.toggle(4)
        #expect(model.selected == [1, 3], "never replaced, never added")
        model.toggle(1)
        #expect(model.selected == [3])
        model.toggle(4)
        #expect(model.selected == [3, 4])
        #expect(model.canVote)
    }

    @Test func theCheckedAnswersAreSentTogetherOnce() async {
        let voter = RecordingVoter(.success(Self.confirmation))
        let model = make(voter)
        model.toggle(3)
        model.toggle(1)
        await model.vote()
        await model.vote()
        #expect(voter.votes == [[1, 3]])
        #expect(model.phase == .voted)
        #expect(!model.offersVote)
    }

    @Test func anUnconfirmedVoteIsNeverSentAgain() async {
        let voter = RecordingVoter(.failure(.unconfirmed(.unrecognizedAnswer(message: nil))))
        let model = make(voter)
        model.toggle(1)
        model.toggle(2)
        await model.vote()
        #expect(model.phase == .settled)
        model.toggle(3)
        await model.vote()
        #expect(voter.votes == [[1, 2]])
    }

    @Test func theResultsAreOfferedToo() async {
        let voter = RecordingVoter(.success(Self.confirmation))
        let model = make(voter)
        #expect(model.canShowResults)
        await model.showResults()
        #expect(voter.resultsRequests == 1)
        #expect(voter.votes.isEmpty)
    }

    @Test func withoutAnAccountNothingIsOffered() {
        let model = make(nil)
        model.toggle(1)
        #expect(model.voterMissing && !model.offersVote && model.selected.isEmpty)
    }

    @Test func theHintIsLegacys() {
        #expect(PollMessages.choicesHint(maxChoices: 7) == "7 choix possibles")
        #expect(PollMessages.choicesHint(maxChoices: 1) == nil)
    }
}
