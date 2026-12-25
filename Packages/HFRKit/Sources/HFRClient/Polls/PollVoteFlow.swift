// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
import HFRParsing

/// Poll vote (LOT-054, audit D11): sends the answer chosen on a topic page's voting form in the account's session and
/// reports it done only when HFR confirmed it with its vote sentence (`W42`).
///
/// The vote is sent once: the transport never retries, and a failure after sending is `unconfirmed`, never a success
/// nor a plain failure. It leaves only once LOT-044 confirmed the session just before it, as every flag write (#314).
/// Legacy posted the form's hidden fields from an unordered dictionary, without `sondage_submit`, and called any answer
/// without a `.hop` link a success (`PollData.swift:45-99` @ 2440d79); this flow sends the captured body and reads
/// HFR's own sentence.
public struct PollVoteFlow: Sendable {
    /// What the vote asks before it leaves: the health of the account session, from one GET of HFR (LOT-044).
    typealias SessionCheck = SessionRefreshFlow.WriteCheck
    private typealias Exchange = WriteExchange<PollVoteError>

    /// The session check of the public entry point.
    private let refresh: SessionRefreshFlow

    /// Creates the flow.
    public init() {
        self.init(refresh: SessionRefreshFlow())
    }

    /// A flow whose session check is `refresh` (tests: a refresh flow with scripted probes).
    init(refresh: SessionRefreshFlow) {
        self.refresh = refresh
    }

    /// Votes for the answers `choices` (`PollOption.id`s, no more than `Poll.maxChoices`) of `poll`, a voting form read from a
    /// topic page by `PollParser`, in `session`.
    ///
    /// The form is checked first, then the session (one GET of the profile page, which also records a fresh token, unless
    /// one confirmed it less than 60 s ago, #1424),
    /// then one POST to `/user/vote.php?config=hfr.inc` carries the account's token.
    /// - Throws: `notVotable`, `unsupportedPoll`, `invalidChoice`, `sessionNotConfirmed`, `loginChanged`, `missingToken`,
    ///   `alreadyVoted`, `notLoggedIn`, `rejected`, `unconfirmed`, `network`.
    public func vote(_ choices: Set<Int>, in poll: Poll, session: HFRSession) async throws(PollVoteError) -> PollVoteResult {
        try await refresh.gatedWrite(in: session) { check async throws(PollVoteError) -> PollVoteResult in
            try await submit(.vote(choices), of: poll, through: session, after: check)
        }
    }

    /// Votes for one answer: `vote(_:in:session:)` with `choice` alone.
    public func vote(_ choice: Int, in poll: Poll, session: HFRSession) async throws(PollVoteError) -> PollVoteResult {
        try await vote([choice], in: poll, session: session)
    }

    /// « Voir les résultats » of `poll` (#684): sends the voting form's second submit, without an answer, which **forfeits the
    /// account's vote** (`R684a`, `W684`, `R684b`). The caller asks the user first, as legacy (`PollView.swift:167-174` @ 87fe0d1c).
    ///
    /// Same form check, session check, single send and answers as `vote`; HFR confirms it with the vote's own sentence, so the
    /// result's `choice` is nil. Reload the topic to read the results.
    /// - Throws: as `vote`, except `invalidChoice`.
    public func viewResults(of poll: Poll, session: HFRSession) async throws(PollVoteError) -> PollVoteResult {
        try await refresh.gatedWrite(in: session) { check async throws(PollVoteError) -> PollVoteResult in
            try await submit(.viewResults, of: poll, through: session, after: check)
        }
    }

    // MARK: - Steps

    /// `vote`, sent only when `check` says the account session is valid; a form that cannot be sent asks nothing.
    func vote(
        _ choice: Int, in poll: Poll, through session: any PostingSession, after check: SessionCheck
    ) async throws(PollVoteError) -> PollVoteResult {
        try await submit(.vote([choice]), of: poll, through: session, after: check)
    }

    /// Either submit of the voting form, sent only when `check` says the account session is valid.
    func submit(
        _ action: PollVoteForm.Action, of poll: Poll, through session: any PostingSession, after check: SessionCheck
    ) async throws(PollVoteError) -> PollVoteResult {
        let form = try PollVoteForm(poll: poll, action: action)
        // The login the check is about: the vote leaves only while the session still holds it (#340, CodeRabbit on #412).
        let seed = try await Exchange.confirmSession(check, in: session)
        return try await vote(form, through: session, since: seed)
    }

    /// Sends `form` with the session's token, without any session check.
    func vote(_ form: PollVoteForm, through session: any PostingSession) async throws(PollVoteError) -> PollVoteResult {
        try await vote(form, through: session, since: await session.hashCheckSeed())
    }

    /// Sends `form` once, only while `session` holds `seed`'s login (identity and login generation; the token may have
    /// been refreshed by the check): a login adopted after the check would send the vote as that login.
    func vote(
        _ form: PollVoteForm, through session: any PostingSession, since seed: HashCheckSeed
    ) async throws(PollVoteError) -> PollVoteResult {
        let response = try await Exchange.send(through: session, since: seed) { token in
            // A redirect is not followed: HFR answers the vote in place (`W42`-`W44`), anything else is not its
            // confirmation.
            HTTPRequest.post(Self.voteURL, form: form.body(token: token), redirectPolicy: .doNotFollow)
        }
        let answer = await WriteAnswer.read(response, context: .pollVote, requestURL: Self.voteURL, in: session)
        return try Self.confirmation(of: form, answer)
    }

    // MARK: - Helpers

    /// The vote form's action (`R32a`, `R32b`, `R83`), the URL `W42` posted to.
    static let voteURL: URL = {
        guard let url = URL(string: "https://forum.hardware.fr/user/vote.php?config=hfr.inc") else {
            preconditionFailure("The vote URL literal is valid")
        }
        return url
    }()

    /// HFR's sentence to a second vote, from the same account (`W43`) or a linked one (`W44`).
    static let alreadyVotedSentence = "Désolé, vous avez déjà voté !"

    /// Success needs LOT-037's vote confirmation (`Context.pollVote`): a link-less `.hop` with exactly HFR's vote
    /// sentence and a refresh to the forum (`W42`). The write confirmations ("avec succès") are not a vote's.
    private static func confirmation(of form: PollVoteForm, _ answer: WriteAnswer) throws(PollVoteError) -> PollVoteResult {
        if case .rejected(let message) = answer, message == alreadyVotedSentence { throw .alreadyVoted }
        let confirmation = try Exchange.confirmation(answer)
        let refreshURL = try Exchange.refreshURL(of: confirmation)
        // The sentence names no poll; the refresh to the topic page is HFR's only tie to this vote (`W42`). The sentence
        // is the vote's own (`Context.pollVote`), so another topic's refresh is an answer this vote cannot read, not
        // another write's confirmation (drift 3 of #1544: kept, `PollVoteFlowTests` pins it).
        guard isPage(of: form.topic, refreshURL) else {
            throw .unconfirmed(.unrecognizedAnswer(message: confirmation.message))
        }
        return PollVoteResult(topic: form.topic, choices: form.choices, message: confirmation.message, refreshURL: refreshURL)
    }
}

extension PollVoteFlow {
    /// `url` is a page of `topic` as `W42` refreshes to it: `/hfr/<cat>/<sub>/sujet_<post>_<page>.htm`, or without the
    /// sub-forum directory for a topic at a category's root (the list links of `R04`, `R27`). A topic number is one
    /// category's, so both count: the category slug must be the forum `ForumCatalogue` maps to the form's `cat`
    /// (`Programmation` = 10 on `W42`/`R83`), the file name `sujet_<post>_<page>.htm`.
    static func isPage(of topic: TopicID, _ url: URL) -> Bool {
        let parts = url.pathComponents
        guard
            parts.count == 4 || parts.count == 5, parts[0] == "/", parts[1] == "hfr",
            ForumCatalogue.categoryID(forPath: "/hfr/\(parts[2])/liste_sujet-1.htm") == topic.category,
            let name = parts.last
        else { return false }
        guard name.hasPrefix("sujet_\(topic.topic)_"), name.hasSuffix(".htm") else { return false }
        let page = name.dropFirst("sujet_\(topic.topic)_".count).dropLast(".htm".count)
        return PositiveInteger.parse(String(page)) != nil
    }
}

/// A voting form ready to send: the captured fields of the poll block and one of its two submits.
///
/// Only the captured forms are accepted: the hidden inputs `cat, p, page, sondage, owntopic, subcat, numeropost, hash_check` with
/// numeric values, and either single-choice radios named `reponse` valued 1...N (`R32a`, `R32b`, `R83`) or, in a multi-choice
/// poll, one checkbox per answer named `reponse1`...`reponseN` valued 1 (`R111a`, captured logged out only).
struct PollVoteForm: Sendable, Equatable {
    /// The hidden inputs other than the token, in the form's document order.
    static let fieldOrder = ["cat", "p", "page", "sondage", "owntopic", "subcat", "numeropost"]
    /// The radio name of every answer (`R32a`, `R32b`, `R83`); a checkbox's is this and its position (`R111a`).
    static let answerField = "reponse"

    /// Values of `fieldOrder`, in that order.
    let values: [String]
    /// The topic, from `cat` and `numeropost`.
    let topic: TopicID
    /// Whether the answers are checkboxes (`Poll.maxChoices` above 1).
    let isMultiChoice: Bool
    /// The submit pressed.
    let action: Action

    /// The two submits of the form (`R684a`; legacy `PollVoteSubmitter.Action`, `PollData.swift:48-51` @ 87fe0d1c).
    enum Action: Sendable, Equatable {
        /// « Voter » for the answers at these positions (`W42`).
        case vote(Set<Int>)
        /// « Voir les résultats », without an answer (`W684`).
        case viewResults
    }

    /// The chosen answers' positions; empty for « Voir les résultats ».
    var choices: Set<Int> {
        if case .vote(let choices) = action { choices } else { [] }
    }

    /// Checks `poll` and `choice`; nothing is sent.
    /// - Throws: `notVotable`, `unsupportedPoll`, `invalidChoice`.
    init(poll: Poll, choice: Int) throws(PollVoteError) {
        try self.init(poll: poll, action: .vote([choice]))
    }

    /// Checks `poll` and the choices of `action`; nothing is sent.
    /// - Throws: `notVotable`, `unsupportedPoll`, `invalidChoice`.
    init(poll: Poll, action: Action) throws(PollVoteError) {
        guard case .votable(let options, let hiddenFields) = poll.kind else { throw .notVotable }
        let isMultiChoice = poll.maxChoices > 1
        guard
            !options.isEmpty,
            options.allSatisfy({ $0.fieldName == Self.answerField(of: $0.id, isMultiChoice: isMultiChoice) }),
            Set(hiddenFields.keys) == Set(Self.fieldOrder + ["hash_check"])
        else { throw .unsupportedPoll }
        var values: [String] = []
        for name in Self.fieldOrder {
            guard let value = hiddenFields[name], Self.isDigits(value) else { throw .unsupportedPoll }
            values.append(value)
        }
        guard
            let category = hiddenFields["cat"].flatMap(PositiveInteger.parse),
            let post = hiddenFields["numeropost"].flatMap(PositiveInteger.parse)
        else { throw .unsupportedPoll }
        if case .vote(let choices) = action {
            guard !choices.isEmpty, choices.count <= poll.maxChoices, choices.isSubset(of: options.map(\.id))
            else { throw .invalidChoice }
        }
        self.values = values
        self.topic = TopicID(category: .forum(category), topic: post)
        self.isMultiChoice = isMultiChoice
        self.action = action
    }

    /// The input name of the answer at `position`.
    private static func answerField(of position: Int, isMultiChoice: Bool) -> String {
        isMultiChoice ? answerField + String(position) : answerField
    }

    /// The body `W42` or `W684` sent: the form's controls in document order (the token before and after the block's hidden
    /// inputs), then the chosen `reponse` and the "Voter" button, or "Voir les résultats" alone. HFR accepted both; another
    /// order or a body without `sondage_submit` was not tried.
    ///
    /// A multi-choice vote sends one `reponseK=1` per chosen answer in their place, as legacy (`PollData.swift:63-70` @ 87fe0d1c) and
    /// as a browser sends `R111a`'s checked boxes; no such vote was captured.
    func body(token: String) -> FormBody {
        var fields: [(String, String)] = [("hash_check", token)]
        fields += zip(Self.fieldOrder, values).map { ($0, $1) }
        fields.append(("hash_check", token))
        switch action {
        case .vote(let choices):
            fields += choices.sorted().map {
                (Self.answerField(of: $0, isMultiChoice: isMultiChoice), isMultiChoice ? "1" : String($0))
            }
            fields.append(("sondage_submit", "Voter"))
        case .viewResults: fields.append(("sondage_submit", "Voir les résultats"))
        }
        return FormBody(fields)
    }

    /// ASCII digits only, at least one.
    private static func isDigits(_ text: String) -> Bool {
        !text.isEmpty && text.utf8.allSatisfy { (48...57).contains($0) }
    }
}
