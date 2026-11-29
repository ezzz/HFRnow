import Foundation
import HFRNetwork

/// The session check of the gated writes (#314), shared by every one of them so the rule lives in one place (#1424).
extension SessionRefreshFlow {
    /// What a gated write asks before it leaves: the health of the account session.
    typealias WriteCheck = () async throws(NetworkError) -> SessionHealth

    /// How long a check HFR confirmed lets further gated writes of the same login leave without a new check (operator
    /// decision of 2026-11-29 on #1424).
    static let confirmedCheckWindow: TimeInterval = 60

    /// The check before a gated write: `valid` without asking HFR while `session` holds a check HFR confirmed less than
    /// `confirmedCheckWindow` ago for the login it still holds (same `md_user`, same login generation); else
    /// `refresh(_:now:)`, whose valid answer starts a new window.
    func checkBeforeWrite(_ session: HFRSession) async throws(NetworkError) -> SessionHealth {
        let now = clock()
        if await session.holdsRecentConfirmedCheck(now: now, window: Self.confirmedCheckWindow) { return .valid }
        return try await refresh(session, now: now)
    }

    /// Runs a gated write with `checkBeforeWrite` as its check; a write that fails, whatever the cause, drops the
    /// session's confirmed check, so the next one asks HFR again.
    func gatedWrite<Value, Failure: Error>(
        in session: HFRSession, _ write: (_ check: @escaping WriteCheck) async throws(Failure) -> Value
    ) async throws(Failure) -> Value {
        let check: WriteCheck = { () async throws(NetworkError) -> SessionHealth in try await checkBeforeWrite(session) }
        do throws(Failure) {
            return try await write(check)
        } catch {
            await session.clearConfirmedCheck()
            throw error
        }
    }
}

extension HFRSession {
    /// Whether a check HFR confirmed less than `window` before `now` covers the login this session holds now: same usable
    /// `md_user`, same login generation. A date after `now` (a clock moved back) covers nothing.
    func holdsRecentConfirmedCheck(now: Date, window: TimeInterval) -> Bool {
        guard let confirmedCheck, let identity = userKey(now: now) else { return false }
        let elapsed = now.timeIntervalSince(confirmedCheck.date)
        return confirmedCheck.identity == identity && confirmedCheck.loginGeneration == loginGeneration
            && elapsed >= 0 && elapsed < window
    }
}
