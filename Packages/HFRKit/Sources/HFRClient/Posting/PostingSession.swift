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
