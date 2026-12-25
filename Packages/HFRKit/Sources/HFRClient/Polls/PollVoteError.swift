// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import HFRNetwork

/// Why a poll vote did not end with HFR's confirmation.
///
/// `notVotable`, `unsupportedPoll`, `invalidChoice`, `sessionNotConfirmed`, `loginChanged`, `missingToken` and `network` mean
/// the vote was not sent. `alreadyVoted`, `notLoggedIn` and `rejected` mean HFR refused it. `unconfirmed` means the vote may have
/// reached HFR: the app reloads the topic page to see the poll instead of voting again on its own.
/// No case carries a token or a cookie; `rejected` carries HFR's own sentence.
public enum PollVoteError: Error, Sendable, Equatable {
    /// The poll shows its results (closed, or already voted): there is no form to send; nothing was requested.
    case notVotable
    /// The voting form is not a captured one (other hidden fields, a non-numeric value, an answer field other than `reponse`, or
    /// than `reponseK` in a multi-choice poll): its body would be guessed, so nothing was requested.
    case unsupportedPoll
    /// No choice, one that is not an answer of the poll, or more of them than the poll allows; nothing was requested.
    case invalidChoice
    /// The account session was not confirmed logged in just before the vote (LOT-044 `SessionRefreshFlow`, never
    /// `.valid` here); the vote was not sent.
    case sessionNotConfirmed(SessionHealth)
    /// A login was adopted in the session after its check (another account, or the same one again), or the session held
    /// no login when the check began (#1544): the vote was not sent, so it cannot leave as a login nobody checked (#340).
    /// The app may vote again.
    case loginChanged
    /// The session holds no `hash_check`; nothing was sent.
    case missingToken
    /// HFR answered "Désolé, vous avez déjà voté !": this account, or a linked account of the same person, voted
    /// already (`W43`, `W44`).
    case alreadyVoted
    /// HFR refused the vote with its "vous devez être enregistré" sentence (the `W17c` shape; no vote answer captured).
    case notLoggedIn
    /// HFR refused the vote (a `.hop` with a link or a button, a bad token) with this sentence.
    case rejected(message: String?)
    /// The vote may have been counted, but HFR's confirmation of it was not read.
    case unconfirmed(PollVoteUncertainty)
    /// The vote could not be sent: it never reached HFR. Also the failure of the session check before it.
    case network(NetworkError)
}
