// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRNetwork

/// The account session a write runs in: its cookies send the form request and the POST, and it records the form's token.
///
/// `HFRSession` is the real one; tests script the answers. Being an actor gives a `PostingForm` a session identity it
/// can keep, so a form is always submitted through the session that fetched it (decision Q-8).
protocol PostingSession: Actor, HTTPTransport {
    /// The last token recorded for the account; nil when none was read yet.
    var hashCheck: String? { get }
    /// Value of a usable `md_user` (see `HFRSession.userKey(now:)`).
    func userKey(now: Date) -> String?
    /// Records the `hash_check` read from a form page (HFR-PROTOCOL §5: refreshed from parse results by `HFRClient`).
    func updateHashCheck(_ value: String?)
    /// Moves on every adopted login (see `HFRSession.loginGeneration`).
    var loginGeneration: Int { get }
    /// Drops the confirmed check of the gated writes (`HFRSession.clearConfirmedCheck`): HFR answered this session logged
    /// out (#1424).
    func clearConfirmedCheck()
}

extension HFRSession: PostingSession {}

/// What a fenced send did: sent (HFR's answer), or nothing sent and why.
enum FencedSend: Sendable {
    case sent(HTTPResponse)
    case missingToken
    case loginChanged
    case cancelled
}

extension PostingSession {
    /// Checks cancellation, that the session still holds `seed`'s identity and login generation, reads the token and
    /// builds the request in one turn of the session actor, the actor `adoptLogin` runs on: no login lands between the
    /// check and the request built with the checked token. `URLSession` attaches the cookies later, when the task
    /// starts; a login adopted in that window sends the checked token with the new cookies. The vote endpoint's
    /// response to that cross-account pairing is not captured, so the outcome is unverified.
    /// A failure of the exchange itself is thrown.
    ///
    /// With `requiringToken` false (a write without `hash_check`, such as a flag link, #1200 P2), `make` gets the token held
    /// then, possibly empty, and no token is not `missingToken`.
    func send(
        since seed: HashCheckSeed, now: Date = Date(), requiringToken: Bool = true, _ make: @Sendable (String) -> HTTPRequest
    ) async throws(NetworkError) -> FencedSend {
        if Task.isCancelled { return .cancelled }
        guard userKey(now: now) == seed.identity, loginGeneration == seed.loginGeneration else { return .loginChanged }
        let token = hashCheck ?? ""
        if requiringToken, token.isEmpty { return .missingToken }
        return .sent(try await send(make(token)))
    }
}
