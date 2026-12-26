// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
@testable import HFRNetwork
import Testing
@testable import HFRClient

/// #1424 (operator decision of 2026-11-29): a gated write reuses a session check HFR confirmed less than 60 s ago for the
/// same account and login generation; a login, a logout, a failed check or a failed write makes the next write ask again.
/// The check is the real `SessionRefreshFlow` with a scripted probe answered by `R55-p1` (or `W00`, a login form) and a
/// monotonic clock the test moves. Cookie values are fake.
@Suite("Gated writes reuse a confirmed session check for 60 s (#1424)")
struct SessionCheckWindowTests {
    private let fixture = WindowFixture()

    /// Runs one gated write whose body asks `check` and then fails (or succeeds) without any request.
    private static func write(
        through flow: SessionRefreshFlow, in session: HFRSession, failing: Bool
    ) async -> Result<SessionHealth, NetworkError> {
        do throws(NetworkError) {
            return .success(try await flow.gatedWrite(in: session) { check async throws(NetworkError) -> SessionHealth in
                let health = try await check()
                if failing { throw .offline }
                return health
            })
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Window

    @Test("A burst of gated writes within 60 s costs one check")
    func burstCostsOneCheck() async throws {
        let factory = ProbeFactory(try fixture.step())
        let flow = fixture.refresh(factory)
        let session = fixture.account()
        for offset in [0, 10, 20, 29, 0.9] {
            fixture.clock.advance(by: offset)
            #expect(try await flow.checkBeforeWrite(session) == .valid)
        }
        #expect(factory.probes.count == 1)
    }

    @Test(
        "The window is 60 s of the monotonic clock from the check's start; a check dated after the caller's instant covers nothing",
        arguments: [(59.0, 1), (60.0, 2), (61.0, 2), (-1.0, 2)]
    )
    func windowEdges(elapsed: Double, checks: Int) async throws {
        let factory = ProbeFactory(try fixture.step())
        let flow = fixture.refresh(factory)
        let session = fixture.account()
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        fixture.clock.advance(by: elapsed)
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        #expect(factory.probes.count == checks)
    }

    @Test("A plain refresh that HFR confirms starts a window too; the gate reads the session, not the flow")
    func windowLivesOnTheSession() async throws {
        let factory = ProbeFactory(try fixture.step())
        let session = fixture.account()
        #expect(try await fixture.refresh(factory).refresh(session) == .valid)
        fixture.clock.advance(by: 30)
        #expect(try await fixture.refresh(factory).checkBeforeWrite(session) == .valid)
        #expect(factory.probes.count == 1)
    }

    // MARK: - Invalidation

    /// What happens to the account session between two gated writes.
    enum Change: CaseIterable, Sendable {
        /// A login installed (`advanceLoginGeneration`, as `adoptLogin` and synced credentials do).
        case loginGeneration
        /// `adoptLogin` of the same account with the same cookies.
        case reloginSameAccount
        /// The jar emptied, then the same cookies put back without a login.
        case cookiesRemovedThenRestored
        /// HFR's `md_user=deleted` merged, then the same `md_user` merged back without a login.
        case deletedMarkerThenRestored
        /// Another account's `md_user` merged, then the first one merged back.
        case otherIdentityThenRestored
        /// HFR's stale-session page answered a poll of this session (`confirmStaleSession` is `expired`).
        case staleSessionPage
    }

    @Test("A login change, a logout or HFR's stale-session page between two writes makes the second one ask HFR again",
          arguments: Change.allCases)
    func loginChangeOrLogoutAsksAgain(change: Change) async throws {
        let factory = ProbeFactory(try fixture.step())
        let flow = fixture.refresh(factory)
        let session = fixture.account()
        let start = fixture.start
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        switch change {
        case .loginGeneration:
            await session.advanceLoginGeneration()
        case .reloginSameAccount:
            try await session.adoptLogin(cookies: fixture.identity("user2"), hashCheck: "fake-token", now: start)
        case .cookiesRemovedThenRestored:
            await session.removeAllCookies()
            await session.mergeCookies(fixture.identity("user2"), now: start)
        case .deletedMarkerThenRestored:
            await session.mergeCookies([fixture.cookie("md_user", HFRSession.loggedOutMarker)], now: start)
            await session.mergeCookies([fixture.cookie("md_user", "user2")], now: start)
        case .otherIdentityThenRestored:
            await session.mergeCookies([fixture.cookie("md_user", "user3")], now: start)
            await session.mergeCookies([fixture.cookie("md_user", "user2")], now: start)
        case .staleSessionPage:
            let seed = await session.refreshSeed(now: start)
            #expect(try await session.confirmStaleSession(seed: seed, now: start) == .expired(.credentialsRefused))
        }
        fixture.clock.advance(by: 1)
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        #expect(factory.probes.count == 2)
    }

    @Test("A logged-out session is never valid from the window: no identity, no check, no write")
    func loggedOutSessionIsExpired() async throws {
        let factory = ProbeFactory(try fixture.step())
        let flow = fixture.refresh(factory)
        let session = fixture.account()
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        await session.removeAllCookies()
        #expect(try await flow.checkBeforeWrite(session) == .expired(.noIdentityCookie))
        #expect(factory.probes.count == 1)
    }

    @Test("A check HFR does not confirm is never reused: the next write asks again")
    func unconfirmedCheckIsNotCached() async throws {
        let factory = ProbeFactory(try fixture.step(profilePage: false))
        let flow = fixture.refresh(factory)
        let session = fixture.account()
        #expect(try await flow.checkBeforeWrite(session) == .unconfirmed(.unrecognizedPage))
        fixture.clock.advance(by: 1)
        #expect(try await flow.checkBeforeWrite(session) == .unconfirmed(.unrecognizedPage))
        #expect(factory.probes.count == 2)
    }

    @Test("A refresh that does not confirm the session, or fails, drops a window opened before", arguments: [true, false])
    func failedRefreshDropsTheWindow(thrown: Bool) async throws {
        let factory = ProbeFactory(try fixture.step())
        let flow = fixture.refresh(factory)
        let session = fixture.account()
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        let failing = ProbeFactory(
            thrown ? ScriptedProbe.Step(reply: .failure(.timedOut)) : try fixture.step(profilePage: false)
        )
        _ = try? await fixture.refresh(failing).refresh(session)
        fixture.clock.advance(by: 1)
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        #expect(factory.probes.count == 2)
    }

    @Test("A check in flight when the window is dropped (a write failed meanwhile) does not reopen it once adopted")
    func checkStartedBeforeADropRecordsNothing() async throws {
        let session = fixture.account()
        let racing = ProbeFactory(try fixture.step(during: { await session.clearConfirmedCheck() }))
        #expect(try await fixture.refresh(racing).checkBeforeWrite(session) == .valid)
        let factory = ProbeFactory(try fixture.step())
        fixture.clock.advance(by: 1)
        #expect(try await fixture.refresh(factory).checkBeforeWrite(session) == .valid)
        #expect(factory.probes.count == 1)
    }

    @Test("Two accounts never share a confirmed check, even with the same md_user")
    func accountsDoNotShare() async throws {
        let factory = ProbeFactory(try fixture.step())
        let flow = fixture.refresh(factory)
        let first = fixture.account()
        let second = fixture.account()
        #expect(try await flow.checkBeforeWrite(first) == .valid)
        #expect(try await flow.checkBeforeWrite(second) == .valid)
        #expect(factory.probes.count == 2)
        let other = fixture.account("user3")
        let otherFactory = ProbeFactory(try fixture.step(user: "user3"))
        #expect(try await fixture.refresh(otherFactory).checkBeforeWrite(other) == .valid)
        #expect(otherFactory.probes.count == 1)
        #expect(try await flow.checkBeforeWrite(first) == .valid)
        #expect(factory.probes.count == 2)
    }

    @Test("A failed gated write drops the window; a successful one keeps it", arguments: [true, false])
    func failedWriteDropsTheWindow(failing: Bool) async throws {
        let factory = ProbeFactory(try fixture.step())
        let flow = fixture.refresh(factory)
        let session = fixture.account()
        let first = await Self.write(through: flow, in: session, failing: failing)
        #expect(first == (failing ? .failure(.offline) : .success(.valid)))
        fixture.clock.advance(by: 1)
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        #expect(factory.probes.count == (failing ? 2 : 1))
    }
}
