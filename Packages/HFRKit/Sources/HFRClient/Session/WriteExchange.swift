// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
import HFRParsing

// The steps every write to HFR shares (#1544, family E1 of #836): confirm the session, send once (behind the login fence
// or not), read HFR's answer, and decide success, refusal or unconfirmed. Each flow keeps its body, its own confirmation
// sentence and its error type; the rules below are written once.

/// The failures of a session gate (LOT-044, #314), in a write's own error type.
protocol WriteGateFailure: Error {
    /// The check could not be done, or the write was cancelled before it left: nothing was sent.
    static func network(_ error: NetworkError) -> Self
    /// The check did not say `valid`: nothing was sent.
    static func sessionNotConfirmed(_ health: SessionHealth) -> Self
    /// A login, a logout or another account landed in the session: nothing was sent.
    static var sessionChanged: Self { get }
}

/// The failures of a write's exchange and of HFR's answer, in the write's own error type.
protocol WriteFailure: Error {
    /// Nothing left the device (cancelled first, or a request the transport refuses to send).
    static func network(_ error: NetworkError) -> Self
    /// The session no longer holds the login the write is fenced on: nothing was sent.
    static var sessionChanged: Self { get }
    /// HFR's logged-out sentence.
    static var notLoggedIn: Self { get }
    /// HFR refused the write with this sentence.
    static func rejected(message: String?) -> Self
    /// The request may have reached HFR: never retried.
    static func unconfirmed(_ uncertainty: WriteUncertainty) -> Self
}

/// The failures of a gated write, fenced on the checked login, that sends the session's token.
protocol GatedWriteFailure: WriteGateFailure, WriteFailure {
    /// The session holds no `hash_check` when the write is built: nothing was sent.
    static var missingToken: Self { get }
}

/// The shared steps of a write whose errors are `Failure`.
enum WriteExchange<Failure: Error> {}

extension WriteExchange where Failure: WriteGateFailure {
    /// Lets a write leave only after a `valid` check of `session`; a check that could not be done is a `network` failure.
    /// Returns the login the session held before the check, which the write is fenced on (#1200 P2, #340): a session
    /// that held none sends nothing (`sessionChanged`).
    static func confirmSession(
        _ check: SessionRefreshFlow.WriteCheck, in session: any PostingSession
    ) async throws(Failure) -> HashCheckSeed {
        if Task.isCancelled { throw Failure.network(.cancelled) }
        let seed = await session.hashCheckSeed()
        let health: SessionHealth
        do throws(NetworkError) {
            health = try await check()
        } catch {
            throw Failure.network(error)
        }
        guard health == .valid else { throw Failure.sessionNotConfirmed(health) }
        if Task.isCancelled { throw Failure.network(.cancelled) }
        guard seed.identity != nil else { throw Failure.sessionChanged }
        return seed
    }
}

extension WriteExchange where Failure: WriteFailure {
    /// The last check of a write whose form carries its own token (posting, alert, #342): nothing has left the device, so a
    /// cancellation is a plain failure; it wins over a changed session and is checked again after the identity lookup's
    /// suspension. The form's token belongs to `seed`'s account: after a logout or a login of another account the write
    /// is `sessionChanged`. A re-login of the same account keeps the form usable (its token is HFR's to judge, #315), so
    /// the identity is compared, not the login generation (#340).
    static func checkIdentity(of seed: HashCheckSeed, in session: any PostingSession) async throws(Failure) {
        if Task.isCancelled { throw Failure.network(.cancelled) }
        let current = await session.userKey(now: Date())
        if Task.isCancelled { throw Failure.network(.cancelled) }
        guard let identity = seed.identity, current == identity else { throw Failure.sessionChanged }
    }

    /// Sends `request` once. Before it leaves the device a failure is `network`; after, HFR may have acted: `unconfirmed`.
    static func send(_ request: HTTPRequest, through session: any PostingSession) async throws(Failure) -> HTTPResponse {
        if Task.isCancelled { throw Failure.network(.cancelled) }
        do {
            return try await session.send(request)
        } catch {
            throw sendFailure(error)
        }
    }

    /// HFR's answer read as a confirmation, or the write's failure. Classify it with `WriteAnswer.read` first.
    static func confirmation(_ answer: WriteAnswer) throws(Failure) -> WriteConfirmation {
        switch answer {
        case .confirmed(let confirmation): return confirmation
        case .rejected(let message): throw Failure.rejected(message: message)
        case .loggedOut: throw Failure.notLoggedIn
        case .unconfirmed(let uncertainty): throw Failure.unconfirmed(uncertainty)
        }
    }

    /// The refresh of a confirmation that must have one (every write but the alert, `W46`).
    static func refreshURL(of confirmation: WriteConfirmation) throws(Failure) -> URL {
        guard let url = confirmation.refreshURL else {
            throw Failure.unconfirmed(.unrecognizedAnswer(message: confirmation.message))
        }
        return url
    }

    /// A failure of the exchange itself: a request the transport refused to send never left (`network`), anything else
    /// may have reached HFR (`unconfirmed`). Agreed by every write; nothing retries.
    fileprivate static func sendFailure(_ error: NetworkError) -> Failure {
        if case .invalidRequest(let reason) = error { return Failure.network(.invalidRequest(reason: reason)) }
        return Failure.unconfirmed(.transport(error))
    }
}

extension WriteExchange where Failure: GatedWriteFailure {
    /// Sends the request `make` builds once, only while the session holds `seed`'s login, as one turn of the session
    /// actor (`PostingSession.send(since:)`). Before it leaves a failure is `network`; after, `unconfirmed`.
    static func send(
        through session: any PostingSession, since seed: HashCheckSeed, requiringToken: Bool = true,
        _ make: @Sendable (String) -> HTTPRequest
    ) async throws(Failure) -> HTTPResponse {
        let outcome: FencedSend
        do {
            outcome = try await session.send(since: seed, requiringToken: requiringToken, make)
        } catch {
            throw sendFailure(error)
        }
        switch outcome {
        case .sent(let response): return response
        case .loginChanged: throw Failure.sessionChanged
        case .missingToken: throw Failure.missingToken
        case .cancelled: throw Failure.network(.cancelled)
        }
    }
}

/// HFR's confirmation of a write: its `.hop` sentence and, but for the alert (`W46`), its refresh.
struct WriteConfirmation: Sendable, Equatable {
    let message: String
    let refreshURL: URL?
    let refreshAnchor: String?
}

/// HFR's answer to a write, read by LOT-037 in the write's context.
enum WriteAnswer: Sendable, Equatable {
    /// HFR's confirmation shape in this context; the flow still checks that it is its own sentence.
    case confirmed(WriteConfirmation)
    /// A refusal, with HFR's sentence.
    case rejected(message: String?)
    /// HFR's logged-out sentence (`W17c`, `W47`).
    case loggedOut
    /// Neither a confirmation nor a refusal: the write may have been done.
    case unconfirmed(WriteUncertainty)

    /// Classifies `response`. A redirect is never HFR's answer: every write asks with `.doNotFollow` and HFR answers in
    /// place (`W15`, `W42`, `W46`, `W64`, `P03a`), so whatever its body says, it is unconfirmed.
    static func classify(_ response: HTTPResponse, context: HopResponseParser.Context, requestURL: URL) -> WriteAnswer {
        guard !response.isRedirect,
              let answer = try? HopResponseParser.classify(
                  html: response.decodedText().text, context: context, requestURL: requestURL
              )
        else { return .unconfirmed(.unrecognizedAnswer(message: nil)) }
        switch answer.kind {
        case .success:
            guard let message = answer.message else { return .unconfirmed(.unrecognizedAnswer(message: nil)) }
            return .confirmed(
                WriteConfirmation(message: message, refreshURL: answer.refreshURL, refreshAnchor: answer.refreshAnchor)
            )
        case .rejected: return .rejected(message: answer.message)
        case .loggedOut: return .loggedOut
        case .alreadyAlerted, .unrecognized: return .unconfirmed(.unrecognizedAnswer(message: answer.message))
        }
    }

    /// `classify`, and HFR's own word that `session` is logged out drops its confirmed check: no gated write may lean on
    /// an earlier check (#1424).
    static func read(
        _ response: HTTPResponse, context: HopResponseParser.Context, requestURL: URL, in session: any PostingSession
    ) async -> WriteAnswer {
        let answer = classify(response, context: context, requestURL: requestURL)
        if answer == .loggedOut { await session.clearConfirmedCheck() }
        return answer
    }
}

// MARK: - The writes' error types

extension TopicFlagError: GatedWriteFailure {}
extension MPThreadDeleteError: GatedWriteFailure {}
extension PostingError: WriteFailure {}
extension ModeratorAlertError: WriteFailure {}

extension PollVoteError: GatedWriteFailure {
    /// The vote names a changed login `loginChanged` (public since LOT-054; the app's text for it is the same).
    static var sessionChanged: PollVoteError { .loginChanged }
}

extension GroupRosterError: WriteGateFailure {
    /// The reply carries the roster: a check that could not be done fails it as a reply would.
    static func network(_ error: NetworkError) -> GroupRosterError { .posting(.network(error)) }
    static var sessionChanged: GroupRosterError { .posting(.sessionChanged) }
}
