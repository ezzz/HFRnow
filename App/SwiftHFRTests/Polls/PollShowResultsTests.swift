import Foundation
import HFRClient
import HFRModels
import HFRNetwork
@testable import SwiftHFR
import Testing

/// A scripted voter: never a session, so nothing can leave the test.
private final class ScriptedResultsVoter: PollVoting, @unchecked Sendable {
    private let lock = NSLock()
    private var asked = 0
    private let outcome: Result<PollVoteResult, PollVoteError>
    private let gate: ReaderGate?

    init(_ outcome: Result<PollVoteResult, PollVoteError>, gate: ReaderGate? = nil) {
        self.outcome = outcome
        self.gate = gate
    }

    var resultsRequests: Int { lock.withLock { asked } }

    func vote(_ choices: Set<Int>, in poll: Poll) async throws(PollVoteError) -> PollVoteResult {
        Issue.record("« Voir les résultats » never votes")
        throw .invalidChoice
    }

    func viewResults(of poll: Poll) async throws(PollVoteError) -> PollVoteResult {
        lock.withLock { asked += 1 }
        await gate?.wait()
        return try outcome.get()
    }
}

/// #684: « Voir les résultats » of a votable poll (`PollView.swift:54-86, 167-174, 258` @ 87fe0d1c) asks first, sends once, then
/// shows the results.
@MainActor
struct PollShowResultsTests {
    nonisolated private static let votable = Poll(
        question: "Q ?",
        kind: .votable(options: [PollOption(id: 1, text: "Oui", fieldName: "reponse")], hiddenFields: ["cat": "13"])
    )
    nonisolated private static let results = Poll(
        question: "Q ?", kind: .results([PollResult(id: 1, label: "Oui", percentage: 100, voteCount: 1)])
    )
    /// HFR's answer to « Voir les résultats » is the vote's sentence (`W684`).
    nonisolated private static let confirmation = PollVoteResult(
        topic: readerTopic, choice: nil, message: "Votre vote a bien été pris en compte !",
        refreshURL: url("https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_1.htm")
    )

    /// The model under test and what its page reload did.
    @MainActor
    private final class Rig {
        var model: PollModel?
        var reloads = 0

        init(_ poll: Poll = PollShowResultsTests.votable, voter: ScriptedResultsVoter?, reloaded: Poll? = PollShowResultsTests.results) {
            model = PollModel(poll: poll, voter: voter) { [weak self] in
                self?.reloads += 1
                self?.model?.pageDidReload(reloaded)
            }
        }
    }

    @Test func theButtonOnlyAsksAndNothingIsSent() async throws {
        let voter = ScriptedResultsVoter(.success(Self.confirmation))
        let rig = Rig(voter: voter)
        let model = try #require(rig.model)
        #expect(model.canShowResults)
        model.askToShowResults()
        #expect(model.asksToShowResults)
        #expect(model.phase == .idle)
        // « Annuler »: the alert clears its flag, the vote is still offered.
        model.asksToShowResults = false
        #expect(voter.resultsRequests == 0)
        #expect(rig.reloads == 0)
        #expect(model.offersVote)
    }

    @Test func confirmedItSendsOnceAndShowsTheResultsWithoutClaimingAVote() async throws {
        let voter = ScriptedResultsVoter(.success(Self.confirmation))
        let rig = Rig(voter: voter)
        let model = try #require(rig.model)
        model.toggle(1)
        await model.showResults()
        #expect(voter.resultsRequests == 1)
        #expect(rig.reloads == 1)
        #expect(model.poll == Self.results)
        #expect(model.selected.isEmpty)
        #expect(model.message == nil, "HFR's sentence speaks of a vote nobody cast")
        #expect(!model.offersVote && !model.canShowResults && !model.isBusy)
        await model.showResults()
        #expect(voter.resultsRequests == 1)
    }

    @Test func aPageThatShowsNoResultsSaysSoAndNothingIsSentAgain() async throws {
        let voter = ScriptedResultsVoter(.success(Self.confirmation))
        let rig = Rig(voter: voter, reloaded: nil)
        let model = try #require(rig.model)
        await model.showResults()
        #expect(model.message == "Action envoyée, mais les résultats n'ont pas pu être chargés.")
        #expect(!model.offersVote)
        #expect(model.holdsVote, "a reopened sheet keeps this model, never a fresh form")
        model.askToShowResults()
        #expect(!model.asksToShowResults)
        await model.showResults()
        #expect(voter.resultsRequests == 1)
    }

    @Test(arguments: [PollVoteError.unconfirmed(.transport(.timedOut)), .alreadyVoted])
    func aRequestThatMayHaveCountedReloadsAndIsNeverSentAgain(error: PollVoteError) async throws {
        let voter = ScriptedResultsVoter(.failure(error))
        let rig = Rig(voter: voter, reloaded: nil)
        let model = try #require(rig.model)
        await model.showResults()
        #expect(model.phase == .settled)
        #expect(rig.reloads == 1)
        #expect(model.message == PollMessages.resultsMessage(for: error))
        await model.showResults()
        #expect(voter.resultsRequests == 1)
    }

    @Test(arguments: [
        PollVoteError.network(.offline), .sessionNotConfirmed(.expired(.noIdentityCookie)), .loginChanged, .missingToken,
        .unsupportedPoll, .notLoggedIn, .rejected(message: nil), .sessionNotConfirmed(.unconfirmed(.unrecognizedPage))
    ])
    func aRequestThatDidNotCountIsNotRetriedAndKeepsTheVote(error: PollVoteError) async throws {
        let voter = ScriptedResultsVoter(.failure(error))
        let rig = Rig(voter: voter)
        let model = try #require(rig.model)
        await model.showResults()
        #expect(model.phase == .failed)
        #expect(voter.resultsRequests == 1, "another try is the user's, through the question again")
        #expect(rig.reloads == 0)
        #expect(model.offersVote)
        #expect(model.message?.isEmpty == false)
    }

    @Test func whileItIsSentNeitherSubmitIsOffered() async throws {
        let gate = ReaderGate()
        let voter = ScriptedResultsVoter(.success(Self.confirmation), gate: gate)
        let rig = Rig(voter: voter)
        let model = try #require(rig.model)
        model.toggle(1)
        let sending = Task { await model.showResults() }
        await gate.untilArrived()
        #expect(model.phase == .sending && model.isBusy)
        #expect(!model.canVote && !model.canShowResults && model.holdsVote)
        await model.showResults()
        #expect(voter.resultsRequests == 1)
        await gate.open()
        await sending.value
        #expect(model.poll == Self.results)
    }

    @Test func itIsOfferedOnlyOnAVotablePollWithAnAccount() async throws {
        let voter = ScriptedResultsVoter(.success(Self.confirmation))
        for rig in [Rig(voter: nil), Rig(Self.results, voter: voter)] {
            let model = try #require(rig.model)
            #expect(!model.canShowResults)
            model.askToShowResults()
            #expect(!model.asksToShowResults)
            await model.showResults()
            #expect(model.phase == .idle)
        }
        #expect(voter.resultsRequests == 0)
    }

    @Test func theQuestionIsLegacys() {
        #expect(AlertTitles.pollResultsQuestion == "Voir les résultats ?")
        #expect(AlertVerbs.showPollResults == "Voir les résultats")
        #expect(
            PollMessages.showResultsWarning
                == "Le forum indique qu'après cette action, vous ne pourrez plus voter à ce sondage."
        )
    }

    /// The write forfeits the vote: the only caller in the app is the question's destructive button.
    @Test func onlyTheConfirmButtonSendsTheRequest() throws {
        let sources = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR")
        let files = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        var callers: [String] = []
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            callers += text.split(separator: "\n").filter { $0.contains(".showResults()") }.map(String.init)
        }
        #expect(callers.count == 1)
        #expect(callers.first?.contains("Button(AlertVerbs.showPollResults, role: .destructive)") == true)
    }
}
