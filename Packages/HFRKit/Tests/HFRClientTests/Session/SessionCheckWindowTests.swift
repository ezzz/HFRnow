import Foundation
import HFRModels
@testable import HFRNetwork
import Testing
@testable import HFRClient

/// #1424 (operator decision of 2026-11-29): a gated write reuses a session check HFR confirmed less than 60 s ago for the
/// same account and login generation; a login, a logout, a failed check or a failed write makes the next write ask again.
/// The check is the real `SessionRefreshFlow` with a scripted probe answered by `R55-p1` (or `W00`, a login form) and a
/// clock the test moves. Cookie values are fake.
@Suite("Gated writes reuse a confirmed session check for 60 s (#1424)")
struct SessionCheckWindowTests {
    private let start = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))

    /// A clock the test moves.
    final class TestClock: @unchecked Sendable {
        private let lock = NSLock()
        private var date: Date

        init(_ date: Date) {
            self.date = date
        }

        var now: Date {
            lock.lock()
            defer { lock.unlock() }
            return date
        }

        func advance(by seconds: TimeInterval) {
            lock.lock()
            defer { lock.unlock() }
            date.addTimeInterval(seconds)
        }
    }

    private func cookie(_ name: String, _ value: String) -> StoredCookie {
        StoredCookie(name: name, value: value, domain: ".hardware.fr", path: "/", expiresDate: start.addingTimeInterval(86_400))
    }

    private func identity(_ user: String) -> [StoredCookie] {
        [cookie("md_user", user), cookie("md_passs", "pass")]
    }

    /// An account session that may only contact the loopback host: a write that leaves the gate fails before the network.
    private func account(_ user: String = "user2") -> HFRSession {
        HFRSession(
            cookies: identity(user), hashCheck: "fake-token", now: start, configuration: .ephemeral,
            hosts: .exactHost("127.0.0.1")
        )
    }

    /// A probe answer: the profile page (`R55-p1`, which sets `md_user` again) or the login form (`W00`).
    private func step(profilePage: Bool = true, user: String = "user2") throws -> ScriptedProbe.Step {
        let reply = try Capture.response(profilePage ? "R55-p1-profile-edit-page1" : "W00-login-form-anon")
        return ScriptedProbe.Step(reply: .success(reply), setCookies: [cookie("md_user", user)])
    }

    private func refresh(_ factory: ProbeFactory, _ clock: TestClock) -> SessionRefreshFlow {
        SessionRefreshFlow(clock: { clock.now }) { cookies, now in factory.make(cookies: cookies, now: now) }
    }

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
        let clock = TestClock(start)
        let factory = ProbeFactory(try step())
        let flow = refresh(factory, clock)
        let session = account()
        for offset in [0, 10, 20, 29, 0.9] as [TimeInterval] {
            clock.advance(by: offset)
            #expect(try await flow.checkBeforeWrite(session) == .valid)
        }
        #expect(factory.probes.count == 1)
    }

    @Test(
        "The window is 60 s from the start of the confirmed check, and a clock moved back asks again",
        arguments: [(59.0, 1), (60.0, 2), (61.0, 2), (-1.0, 2)]
    )
    func windowEdges(elapsed: TimeInterval, checks: Int) async throws {
        let clock = TestClock(start)
        let factory = ProbeFactory(try step())
        let flow = refresh(factory, clock)
        let session = account()
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        clock.advance(by: elapsed)
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        #expect(factory.probes.count == checks)
    }

    @Test("A plain refresh that HFR confirms starts a window too; the gate reads the session, not the flow")
    func windowLivesOnTheSession() async throws {
        let clock = TestClock(start)
        let factory = ProbeFactory(try step())
        let session = account()
        #expect(try await refresh(factory, clock).refresh(session, now: clock.now) == .valid)
        clock.advance(by: 30)
        #expect(try await refresh(factory, clock).checkBeforeWrite(session) == .valid)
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
    }

    @Test("A login change or a logout between two writes makes the second one ask HFR again", arguments: Change.allCases)
    func loginChangeOrLogoutAsksAgain(change: Change) async throws {
        let clock = TestClock(start)
        let factory = ProbeFactory(try step())
        let flow = refresh(factory, clock)
        let session = account()
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        switch change {
        case .loginGeneration:
            await session.advanceLoginGeneration()
        case .reloginSameAccount:
            try await session.adoptLogin(cookies: identity("user2"), hashCheck: "fake-token", now: start)
        case .cookiesRemovedThenRestored:
            await session.removeAllCookies()
            await session.mergeCookies(identity("user2"), now: start)
        case .deletedMarkerThenRestored:
            await session.mergeCookies([cookie("md_user", HFRSession.loggedOutMarker)], now: start)
            await session.mergeCookies([cookie("md_user", "user2")], now: start)
        case .otherIdentityThenRestored:
            await session.mergeCookies([cookie("md_user", "user3")], now: start)
            await session.mergeCookies([cookie("md_user", "user2")], now: start)
        }
        clock.advance(by: 1)
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        #expect(factory.probes.count == 2)
    }

    @Test("A logged-out session is never valid from the window: no identity, no check, no write")
    func loggedOutSessionIsExpired() async throws {
        let clock = TestClock(start)
        let factory = ProbeFactory(try step())
        let flow = refresh(factory, clock)
        let session = account()
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        await session.removeAllCookies()
        #expect(try await flow.checkBeforeWrite(session) == .expired(.noIdentityCookie))
        #expect(factory.probes.count == 1)
    }

    @Test("A check HFR does not confirm is never reused: the next write asks again")
    func unconfirmedCheckIsNotCached() async throws {
        let clock = TestClock(start)
        let factory = ProbeFactory(try step(profilePage: false))
        let flow = refresh(factory, clock)
        let session = account()
        #expect(try await flow.checkBeforeWrite(session) == .unconfirmed(.unrecognizedPage))
        clock.advance(by: 1)
        #expect(try await flow.checkBeforeWrite(session) == .unconfirmed(.unrecognizedPage))
        #expect(factory.probes.count == 2)
    }

    @Test(
        "A refresh that does not confirm the session, or fails, drops a window opened before",
        arguments: [true, false]
    )
    func failedRefreshDropsTheWindow(thrown: Bool) async throws {
        let clock = TestClock(start)
        let factory = ProbeFactory(try step())
        let flow = refresh(factory, clock)
        let session = account()
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        let failing = ProbeFactory(
            thrown ? ScriptedProbe.Step(reply: .failure(.timedOut)) : try step(profilePage: false)
        )
        _ = try? await refresh(failing, clock).refresh(session, now: clock.now)
        clock.advance(by: 1)
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        #expect(factory.probes.count == 2)
    }

    @Test("Two accounts never share a confirmed check, even with the same md_user")
    func accountsDoNotShare() async throws {
        let clock = TestClock(start)
        let factory = ProbeFactory(try step())
        let flow = refresh(factory, clock)
        let first = account()
        let second = account()
        #expect(try await flow.checkBeforeWrite(first) == .valid)
        #expect(try await flow.checkBeforeWrite(second) == .valid)
        #expect(factory.probes.count == 2)
        let other = account("user3")
        let otherFactory = ProbeFactory(try step(user: "user3"))
        #expect(try await refresh(otherFactory, clock).checkBeforeWrite(other) == .valid)
        #expect(otherFactory.probes.count == 1)
        #expect(try await flow.checkBeforeWrite(first) == .valid)
        #expect(factory.probes.count == 2)
    }

    @Test("A failed gated write drops the window; a successful one keeps it", arguments: [true, false])
    func failedWriteDropsTheWindow(failing: Bool) async throws {
        let clock = TestClock(start)
        let factory = ProbeFactory(try step())
        let flow = refresh(factory, clock)
        let session = account()
        let first = await Self.write(through: flow, in: session, failing: failing)
        #expect(first == (failing ? .failure(.offline) : .success(.valid)))
        clock.advance(by: 1)
        #expect(try await flow.checkBeforeWrite(session) == .valid)
        #expect(factory.probes.count == (failing ? 2 : 1))
    }

    // MARK: - Through the flows

    @Test("Three favourites added within a minute cost one check and three writes")
    func flagBurstThroughTheFlow() async throws {
        let clock = TestClock(start)
        let factory = ProbeFactory(try step(user: "user1"))
        let flow = refresh(factory, clock)
        let account = HFRSession(cookies: identity("user1"), hashCheck: "fake-token", now: start)
        let page = try FlagCapture.page("P03a")
        let writer = ScriptedFlagSession([page, page, page], hashCheck: "fake-token")
        let link = try FlagCapture.requestURL("P03a")
        for _ in 0..<3 {
            let check: SessionRefreshFlow.WriteCheck = { () async throws(NetworkError) -> SessionHealth in
                try await flow.checkBeforeWrite(account)
            }
            _ = try await TopicFlagFlow().follow(.addFavorite, link: link, through: writer, after: check)
            clock.advance(by: 15)
        }
        #expect(factory.probes.count == 1)
        #expect(await writer.requests.count == 3)
    }

    @Test("Every public gated write that fails makes the next one ask HFR again")
    func failedPublicWritesDropTheWindow() async throws {
        let clock = TestClock(start)
        let factory = ProbeFactory(try step())
        let session = account()
        let refresh = refresh(factory, clock)
        let link = try FlagCapture.requestURL("P03a")
        let poll = try PollVoteFlowTests.poll("R83-public-own-topic-poll-form-logged-in")
        // Each write leaves the gate and is refused by the loopback-only session (`network(.invalidRequest)`).
        _ = try? await TopicFlagFlow(refresh: refresh).addFavorite(link: link, in: session)
        _ = try? await TopicFlagFlow(refresh: refresh).removeFavoriteFromList(FlagSessionGateTests.cuisine, in: session)
        _ = try? await PollVoteFlow(refresh: refresh).vote(1, in: poll, session: session)
        _ = try? await DeletePrivateMessageFlow(refresh: refresh).delete(DeletePrivateMessageFlowTests.thread, in: session)
        #expect(factory.probes.count == 4)
    }
}
