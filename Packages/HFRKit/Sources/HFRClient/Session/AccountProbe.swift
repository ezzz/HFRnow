// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork

/// One read-only page read with an account's cookies, and HFR's verdict when it answers with its stale-session page
/// (LOT-047, #383): what `MPUnreadPoll`, `FlaggedTopicsPoll` and `RESTFlagBucketClient` share (#1550).
///
/// The requests run in an ephemeral probe `HFRSession` seeded with a snapshot of the account's cookies, and nothing is
/// written back: a logged-in answer sets `md_user` and `md_passs` again (`R02`, `R10` metas), and a read that started before
/// a login (LOT-043) or a refresh (LOT-044) must not overwrite what they installed. Refreshing cookies is
/// `SessionRefreshFlow`'s job. The account session is only read, apart from `confirmStaleSession`'s drop of the confirmed
/// check (#1424).
struct AccountProbe: Sendable {
    /// Where an account's probes come from: the account, and a test factory when there is one.
    struct Source: Sendable {
        let account: HFRSession
        let makeProbe: (@Sendable ([StoredCookie]) -> any HTTPTransport)?

        /// The transport a probe sends through: the test factory's, else a fresh session seeded with `cookies` that keeps
        /// the account session's host policy (#365, as `SessionRefreshFlow`).
        func transport(cookies: [StoredCookie]) -> any HTTPTransport {
            makeProbe?(cookies) ?? account.probe(cookies: cookies, now: Date())
        }

        /// A probe seeded with the account's cookies as they are now, read in one actor turn; every read of the probe
        /// goes through the same transport and is judged against the same seed.
        func open() async -> AccountProbe {
            let seed = await account.refreshSeed(now: Date())
            return AccountProbe(account: account, seed: seed, transport: transport(cookies: seed.cookies))
        }
    }

    /// HFR's answer to one read.
    struct Answer: Sendable {
        /// The answer as the transport returned it.
        let response: HTTPResponse
        /// The same answer, decoded once.
        let page: RawPage
        /// The URL that was asked for.
        let requestedURL: URL
        /// The account session's verdict when the answer is HFR's stale-session page served for the request itself:
        /// `expired` while the account still holds the cookies the probe sent, `unconfirmed(.sessionChanged)` when it
        /// changed meanwhile. Nil for every other answer.
        let staleSession: SessionHealth?

        /// The expiry the answer proves, if any: never one for a session that changed since the probe was seeded.
        var expiry: SessionExpiry? {
            if case .expired(let reason)? = staleSession { reason } else { nil }
        }

        /// A 2xx at exactly the requested URL: no redirect was followed nor answered.
        var isServedInPlace: Bool {
            (200..<300).contains(page.statusCode) && page.finalURL == requestedURL
        }
    }

    private let account: HFRSession
    private let seed: RefreshSeed
    private let transport: any HTTPTransport

    /// Sends `request` through the probe; a cancelled task sends nothing.
    /// - Throws: the transport's `NetworkError`, or `.cancelled` when the task is cancelled before the request or while the
    ///   stale-session verdict is read.
    func read(_ request: HTTPRequest) async throws(NetworkError) -> Answer {
        if Task.isCancelled { throw .cancelled }
        let response = try await transport.send(request)
        let page = RawPage(response: response)
        let staleSession: SessionHealth?
        if StaleSessionAnswer.matches(page, requestedURL: request.url) {
            // HFR's own word that it refuses these cookies (`R70a`, `R70b`, `R830t`, the same bytes as `R70c`): a verdict on
            // the account session only while it still holds them.
            staleSession = try await account.confirmStaleSession(seed: seed, now: Date())
        } else {
            staleSession = nil
        }
        return Answer(response: response, page: page, requestedURL: request.url, staleSession: staleSession)
    }
}
