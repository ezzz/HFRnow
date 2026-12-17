// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// What a session refresh learned about an account session (`SessionRefreshFlow`).
///
/// Only `valid` writes to the session. The other outcomes write neither cookies nor `hash_check`: a page
/// that proves nothing must never log an account out (LESSONS 44).
public enum SessionHealth: Sendable, Equatable {
    /// HFR served the account's own profile page with its token: refreshed cookies and `hash_check` were merged.
    case valid
    /// The session cannot be authenticated: no identity to send, or HFR refused the cookies. Nothing changed.
    case expired(SessionExpiry)
    /// HFR's answer proved neither state; the flow wrote nothing.
    case unconfirmed(UnconfirmedSession)
}

/// Why a session is known to be logged out.
///
/// Only rules backed by legacy code or a capture belong here.
public enum SessionExpiry: Sendable, Equatable {
    /// The jar holds no usable `md_user`: never logged in, cookie past its expiry, or `deleted` (`HFRSession.userKey`).
    case noIdentityCookie
    /// HFR answered the account's cookies with its stale-session page (`.hop` "Identifiants invalides !" refreshing to
    /// `unlog.php`, `R70a`–`R70d`): it refuses the stored `md_passs`, so the account must log in again (#383).
    case credentialsRefused
}

/// Why an answer did not confirm the session.
public enum UnconfirmedSession: Sendable, Equatable {
    /// Not the profile page with a non-empty `hash_check`: another page, a redirect, a `.hop` notice or an empty token.
    case unrecognizedPage
    /// After the answer, the probe no longer held the same usable `md_user` (removed, changed or `deleted`).
    case identityNotConfirmed
    /// The account session was logged out, or a login was adopted (another account or the same one), while the refresh ran.
    case sessionChanged
}
