import Foundation
import HFRClient
import HFRModels
import HFRNetwork
@testable import SwiftHFR
import Testing

/// A scripted voter: answers with `outcome`, records what it was asked.
private final class ScriptedVoter: PollVoting, @unchecked Sendable {
    private let lock = NSLock()
    private var asked: [Set<Int>] = []
    private let outcome: Result<PollVoteResult, PollVoteError>

    init(_ outcome: Result<PollVoteResult, PollVoteError>) { self.outcome = outcome }

    var choices: [Set<Int>] { lock.withLock { asked } }

    func vote(_ choices: Set<Int>, in poll: Poll) async throws(PollVoteError) -> PollVoteResult {
        lock.withLock { asked.append(choices) }
        return try outcome.get()
    }

    func viewResults(of poll: Poll) async throws(PollVoteError) -> PollVoteResult { try outcome.get() }
}

/// Holds the model its own reload talks to.
@MainActor
private final class ModelBox {
    var model: PollModel?
}

/// Counts reloads of the topic page.
@MainActor
private final class Reloads {
    var calls = 0
}

@MainActor
struct PollModelTests {
    nonisolated private static let options = [
        PollOption(id: 1, text: "Oui", fieldName: "reponse"), PollOption(id: 2, text: "Non", fieldName: "reponse")
    ]
    nonisolated private static let votable = Poll(question: "Q ?", kind: .votable(options: options, hiddenFields: ["cat": "13"]))
    nonisolated private static let confirmation = PollVoteResult(
        topic: readerTopic, choice: 2, message: "Votre vote a bien été pris en compte !",
        refreshURL: url("https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_1.htm")
    )

    private func make(
        _ poll: Poll = votable, voter: ScriptedVoter?, reloads: Reloads = Reloads()
    ) -> (PollModel, Reloads) {
        (PollModel(poll: poll, voter: voter, reload: { reloads.calls += 1 }), reloads)
    }

    @Test func choosingTwiceClearsAndVoteNeedsAChoice() async {
        let voter = ScriptedVoter(.success(Self.confirmation))
        let (model, _) = make(voter: voter)
        #expect(!model.canVote)
        model.toggle(2)
        #expect(model.canVote)
        model.toggle(2)
        #expect(model.selected.isEmpty)
        await model.vote()
        #expect(voter.choices.isEmpty)
    }

    @Test func anIdThatIsNoAnswerIsIgnored() {
        let (model, _) = make(voter: ScriptedVoter(.success(Self.confirmation)))
        model.toggle(9)
        #expect(model.selected.isEmpty)
    }

    @Test func aConfirmedVoteSendsTheChoiceOnceReloadsAndLocks() async {
        let voter = ScriptedVoter(.success(Self.confirmation))
        let (model, reloads) = make(voter: voter)
        model.toggle(2)
        await model.vote()
        await model.vote()
        #expect(voter.choices == [[2]])
        #expect(reloads.calls == 1)
        #expect(model.phase == .voted)
        // The page came back without results: the only thing legacy says after a counted vote (`PollView.swift:65-84` @ 87fe0d1c).
        #expect(model.message == PollMessages.resultsNotLoaded)
        #expect(!model.offersVote && !model.isBusy)
    }

    /// #2056: a counted vote shows the results and says nothing, as legacy.
    @Test func aCountedVoteShowsTheResultsWithoutASentence() async throws {
        let results = Poll(question: "Q ?", kind: .results([PollResult(id: 1, label: "Oui", percentage: 100, voteCount: 1)]))
        let box = ModelBox()
        let model = PollModel(poll: Self.votable, voter: ScriptedVoter(.success(Self.confirmation))) { box.model?.pageDidReload(results) }
        box.model = model
        model.toggle(1)
        await model.vote()
        #expect(model.phase == .voted)
        #expect(model.poll == results)
        #expect(model.message == nil && !model.isBusy)
    }

    /// The alert's « OK » forgets the error; the vote's state stays.
    @Test func closingTheErrorKeepsTheVotesState() async {
        let (model, _) = make(voter: ScriptedVoter(.failure(.unconfirmed(.unrecognizedAnswer(message: nil)))))
        model.toggle(1)
        await model.vote()
        #expect(model.message?.isEmpty == false)
        model.forgetMessage()
        #expect(model.message == nil)
        #expect(model.phase == .settled && !model.canVote)
    }

    /// The sheet is legacy's (`PollView.swift:148-150, 218-225, 250` @ 87fe0d1c): « Fermer », numbered answers, the error in an alert.
    @Test func theSheetNumbersTheAnswersAndAlertsTheErrors() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Polls/PollSheet.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains(#"Text(verbatim: "\(option.id). \(option.text)")"#))
        #expect(text.contains(".alert(AlertTitles.error, isPresented: hasError, presenting: model.message)"))
        #expect(!text.contains("if let message = model.message"))
    }

    @Test func anUnconfirmedVoteReloadsAndIsNeverSentAgain() async {
        let voter = ScriptedVoter(.failure(.unconfirmed(.transport(.timedOut))))
        let (model, reloads) = make(voter: voter)
        model.toggle(1)
        await model.vote()
        #expect(model.phase == .settled)
        #expect(reloads.calls == 1)
        #expect(model.message?.contains("peut-être") == true)
        #expect(!model.canVote)
        await model.vote()
        #expect(voter.choices == [[1]])
    }

    @Test func alreadyVotedReloadsToShowTheResults() async {
        let (model, reloads) = make(voter: ScriptedVoter(.failure(.alreadyVoted)))
        model.toggle(1)
        await model.vote()
        #expect(model.phase == .settled)
        #expect(reloads.calls == 1)
    }

    @Test(arguments: [
        PollVoteError.network(.offline), .sessionNotConfirmed(.expired(.noIdentityCookie)),
        .sessionNotConfirmed(.unconfirmed(.unrecognizedPage)), .sessionNotConfirmed(.unconfirmed(.sessionChanged)), .notVotable,
        .loginChanged, .missingToken, .invalidChoice,
        .unsupportedPoll, .notLoggedIn, .rejected(message: nil), .rejected(message: "Refus du forum")
    ])
    func aVoteThatDidNotCountKeepsTheSheetOpenForAnotherTry(error: PollVoteError) async {
        let voter = ScriptedVoter(.failure(error))
        let (model, reloads) = make(voter: voter)
        model.toggle(1)
        await model.vote()
        #expect(model.phase == .failed)
        #expect(reloads.calls == 0)
        #expect(model.canVote)
        #expect(model.message?.isEmpty == false)
        await model.vote()
        #expect(voter.choices == [[1], [1]])
    }

    @Test func aRefusalShowsHFRsOwnSentence() async {
        let (model, _) = make(voter: ScriptedVoter(.failure(.rejected(message: "Refus du forum"))))
        model.toggle(1)
        await model.vote()
        #expect(model.message == "Refus du forum")
    }

    @Test func withoutAnAccountTheAnswersAreShownButNotOffered() async {
        let (model, _) = make(voter: nil)
        model.toggle(1)
        #expect(model.voterMissing)
        #expect(!model.offersVote)
        #expect(model.selected.isEmpty)
        await model.vote()
        #expect(model.phase == .idle)
    }

    @Test func aResultsPollOffersNoVote() {
        let voter = ScriptedVoter(.success(Self.confirmation))
        let results = Poll(question: "Q", kind: .results([PollResult(id: 1, label: "Oui", percentage: 100, voteCount: 3)]))
        #expect(!make(results, voter: voter).0.offersVote)
    }

    @Test func theReloadedPollReplacesTheOneShownAndAnUnreadablePageKeepsIt() {
        let (model, _) = make(voter: ScriptedVoter(.success(Self.confirmation)))
        let results = Poll(question: "Q ?", kind: .results([PollResult(id: 1, label: "Oui", percentage: 100, voteCount: 1)]))
        model.pageDidReload(nil)
        #expect(model.poll == Self.votable)
        model.pageDidReload(results)
        #expect(model.poll == results)
        #expect(!model.offersVote)
    }

    @Test func aVoteInFlightOrPossiblyCountedIsKeptForAReopenedSheet() async {
        let (idle, _) = make(voter: ScriptedVoter(.success(Self.confirmation)))
        #expect(!idle.holdsVote)
        let (unconfirmed, _) = make(voter: ScriptedVoter(.failure(.unconfirmed(.unrecognizedAnswer(message: nil)))))
        unconfirmed.toggle(1)
        await unconfirmed.vote()
        #expect(unconfirmed.holdsVote)
        let (failed, _) = make(voter: ScriptedVoter(.failure(.network(.offline))))
        failed.toggle(1)
        await failed.vote()
        #expect(!failed.holdsVote)
    }

    @Test func aVoteInFlightIsHeldAndANewVoteIsRefused() async {
        let gate = ReaderGate()
        let voter = GatedVoter(gate: gate, result: Self.confirmation)
        let model = PollModel(poll: Self.votable, voter: voter, reload: {})
        model.toggle(1)
        let sending = Task { await model.vote() }
        await gate.untilArrived()
        #expect(model.phase == .sending)
        #expect(model.holdsVote)
        #expect(!model.canVote)
        await gate.open()
        await sending.value
        #expect(model.phase == .voted)
        #expect(model.holdsVote)
    }

    @Test func theReaderKeepsTheVoteModelForTheSameAccountAndFeedsItTheReloadedPoll() async throws {
        let results = Poll(question: "Q ?", kind: .results([PollResult(id: 1, label: "Oui", percentage: 100, voteCount: 1)]))
        let loads = LoadCounter()
        let votable = Self.votable
        let pages = FakeTopicPages { target in
            var page = readerPage(page: target.page)
            // The first load carries the voting form; the reload after the vote carries the results.
            page.poll = loads.next() == 1 ? votable : results
            return page
        }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), source: pages)
        await reader.onAppear()
        let voter = ScriptedVoter(.failure(.unconfirmed(.unrecognizedAnswer(message: nil))))
        let first = try #require(reader.pollModel(voter: voter, account: "user1"))
        first.toggle(1)
        await first.vote()
        #expect(first.phase == .settled)
        #expect(pages.requests.count == 2)
        #expect(first.poll == results)
        #expect(!first.offersVote)
        #expect(reader.pollModel(voter: voter, account: "user1") === first)
        #expect(reader.pollModel(voter: voter, account: "user2") !== first)
    }

    @Test func aPageWithoutPollHasNoPollModel() async {
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), source: FakeTopicPages())
        await reader.onAppear()
        #expect(reader.pollModel(voter: nil, account: nil) == nil)
    }
}

/// Numbers the loads a scripted page source answers.
private final class LoadCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func next() -> Int { lock.withLock { count += 1; return count } }
}

/// A voter that holds its answer until the gate opens.
private final class GatedVoter: PollVoting, @unchecked Sendable {
    let gate: ReaderGate
    let result: PollVoteResult

    init(gate: ReaderGate, result: PollVoteResult) {
        self.gate = gate
        self.result = result
    }

    func vote(_ choices: Set<Int>, in poll: Poll) async throws(PollVoteError) -> PollVoteResult {
        await gate.wait()
        return result
    }

    func viewResults(of poll: Poll) async throws(PollVoteError) -> PollVoteResult { result }
}
