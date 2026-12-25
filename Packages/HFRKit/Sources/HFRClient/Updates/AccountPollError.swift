// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import HFRModels
import HFRNetwork

/// Why a read-only poll of an account's page gave no answer: the private messages poll (`MPUnreadPoll`, the home page) and
/// the flagged topics poll (`FlaggedTopicsPoll`, the flags page) share it (#1550).
public enum AccountPollError: Error, Sendable, Equatable {
    /// The page could not be fetched (offline, timeout, HTTP 4xx/5xx, cancellation).
    case network(NetworkError)
    /// HFR answered, but the page is in maintenance, unreadable, or not served in place when the poll asks for that
    /// (`ListPageFailure`).
    case page(ListPageFailure)
    /// HFR refused the account's cookies (its stale-session page, `R70a` on the home page, `R70b` on the flags page), as
    /// `SessionRefreshFlow` reports it (#383).
    case sessionExpired(SessionExpiry)
}

/// Why a private messages poll gave no answer.
public typealias MPUnreadPollError = AccountPollError

/// Why a flagged topics poll gave no answer.
public typealias FlaggedTopicsPollError = AccountPollError
