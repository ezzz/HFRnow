import HFRClient
import HFRModels
import Observation

// Port of HFRswift/Swift/PollView.swift (PollViewModel: selection, submitVote) @ 2440d79. Differences: success only on HFR's own
// confirmation (LOT-054); an unconfirmed vote reloads the topic and cannot be sent again from the same sheet; GAP-059.
// Multi-choice: `toggle`, `PollView.swift:29-41` @ 87fe0d1c (#2018). « Voir les résultats »: `showResults`, `PollView.swift:54-86, 167-174,
// 258` @ 87fe0d1c (#684): nothing is sent when the vote could not be (no account, a form not captured).
/// State of the poll sheet (LOT-136): the chosen answers and the outcome of the vote. The vote itself is `PollVoteFlow`'s.
@MainActor
@Observable
final class PollModel: Identifiable {
    /// Where the vote stands.
    enum Phase: Equatable {
        /// Nothing sent; the user may choose and vote.
        case idle
        /// The vote is on its way.
        case sending
        /// HFR confirmed the vote.
        case voted
        /// The vote may have reached HFR, or HFR said it was already given: the topic is reloaded, nothing is sent again.
        case settled
        /// The vote did not leave or was refused; another try is allowed.
        case failed
    }

    /// The poll on screen; replaced by the reloaded page's poll after a vote.
    private(set) var poll: Poll
    /// The chosen answers' `PollOption.id`s: no more than the poll's `maxChoices`.
    private(set) var selected: Set<Int> = []
    /// Where the vote stands.
    private(set) var phase: Phase = .idle
    /// What went wrong, for legacy's « Erreur » alert (`PollViewModel.errorMessage`); nil when nothing did.
    private(set) var message: String?
    /// The question before « Voir les résultats » is on screen: it forfeits the vote, so nothing is sent until it is answered.
    var asksToShowResults = false
    /// The page is loading with the results, after a counted vote or « Voir les résultats ».
    private(set) var isLoadingResults = false

    /// The account the model votes as (`ComposerServices.account`); nil without one.
    let account: String?
    private let voter: (any PollVoting)?
    /// Told when a vote may have reached HFR without its answer.
    @ObservationIgnored var onUnconfirmed: @MainActor () -> Void = {}
    /// Reloads the topic page, which shows the poll's results; called after a vote that may have been counted.
    private let reload: @MainActor () async -> Void

    /// A model for `poll`; `voter` is nil when no account is current. `reload` refreshes the page the poll came from.
    init(poll: Poll, voter: (any PollVoting)?, account: String? = nil, reload: @escaping @MainActor () async -> Void) {
        self.poll = poll
        self.voter = voter
        self.account = account
        self.reload = reload
    }

    /// The poll has a voting form and an account is current.
    var offersVote: Bool {
        guard voter != nil, case .votable = poll.kind else { return false }
        return phase != .voted && phase != .settled
    }

    /// A voting form is shown but no account is current: the answers are shown, not offered.
    var voterMissing: Bool {
        if case .votable = poll.kind { return voter == nil }
        return false
    }

    /// The "Voter" button is enabled.
    var canVote: Bool { offersVote && !selected.isEmpty && phase != .sending }

    /// « Voir les résultats » is enabled: the vote is still open, and nothing is on its way.
    var canShowResults: Bool { offersVote && phase != .sending }

    /// The sheet waits: for HFR's answer, or for the results.
    var isBusy: Bool { phase == .sending || isLoadingResults }

    /// The page was reloaded: the sheet shows the poll it now carries (the results after a vote); a page without a readable
    /// poll leaves the one shown.
    func pageDidReload(_ reloaded: Poll?) {
        if let reloaded { poll = reloaded }
    }

    /// A vote is on its way, was counted, or may have been: a sheet opened again must keep this model, never start from a
    /// fresh form over a vote that may have been counted.
    var holdsVote: Bool { phase == .sending || phase == .voted || phase == .settled }

    /// Chooses `id`; choosing a chosen answer again clears it (legacy). In a single-choice poll it replaces the chosen answer; in a
    /// multi-choice poll it is added, and ignored once `maxChoices` answers are chosen (`PollView.swift:29-41` @ 87fe0d1c). Ignored
    /// while sending, after a vote, or for an id that is not an answer of the poll.
    func toggle(_ id: Int) {
        guard offersVote, phase != .sending, case .votable(let options, _) = poll.kind, options.contains(where: { $0.id == id })
        else { return }
        if selected.contains(id) {
            selected.remove(id)
        } else if poll.maxChoices == 1 {
            selected = [id]
        } else if selected.count < poll.maxChoices {
            selected.insert(id)
        }
    }

    /// Sends the chosen answers once. A confirmed vote and a vote that may have been counted both reload the topic; a vote
    /// that never left (or HFR refused) keeps the sheet open for another try.
    func vote() async {
        guard canVote, let voter else { return }
        phase = .sending
        message = nil
        do throws(PollVoteError) {
            _ = try await voter.vote(selected, in: poll)
            phase = .voted
            await loadResults()
        } catch {
            await didFail(error, message: PollMessages.message(for: error))
        }
    }

    /// « Voir les résultats »: only asks. The request leaves from the question's confirm button (`showResults`).
    func askToShowResults() {
        guard canShowResults else { return }
        asksToShowResults = true
    }

    /// The user confirmed: gives the vote up, once, then shows the results of the reloaded page. HFR's sentence (« Votre vote a
    /// bien été pris en compte ! », `W684`) is not shown, as after a vote.
    func showResults() async {
        guard canShowResults, let voter else { return }
        phase = .sending
        message = nil
        do throws(PollVoteError) {
            _ = try await voter.viewResults(of: poll)
            phase = .settled
            selected = []
            await loadResults()
        } catch {
            await didFail(error, message: PollMessages.resultsMessage(for: error))
        }
    }

    /// Reloads the page for the results of a confirmed request; only a page without them says so (`handleSubmission`,
    /// `PollView.swift:65-84` @ 87fe0d1c).
    private func loadResults() async {
        isLoadingResults = true
        await reload()
        isLoadingResults = false
        if case .votable = poll.kind { message = PollMessages.resultsNotLoaded }
    }

    /// The alert was closed.
    func forgetMessage() { message = nil }

    /// A write that may have been counted (or that HFR says was already) settles the poll and reloads the topic; any other
    /// failure sent nothing that counted, and another try is allowed.
    private func didFail(_ error: PollVoteError, message text: String) async {
        message = text
        if case .unconfirmed = error { onUnconfirmed() }
        switch error {
        case .unconfirmed, .alreadyVoted:
            phase = .settled
            await reload()
        default:
            phase = .failed
        }
    }
}
