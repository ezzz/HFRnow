// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HFRModels
import Testing
@testable import HFRNetwork

/// The confirmed check a gated write may reuse (#1424), on a real `HFRSession` against a loopback server: an `md_user`
/// changed by a response's `Set-Cookie` never goes through `mergeCookies`, so only the identity comparison stops it.
struct ConfirmedCheckTests {
    private let window: Duration = .seconds(60)

    private func makeSession(user: String) -> HFRSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        return HFRSession(
            cookies: [StoredCookie(name: "md_user", value: user, domain: "127.0.0.1", path: "/")], hashCheck: nil, now: Date(),
            configuration: configuration, hosts: .exactHost("127.0.0.1")
        )
    }

    /// Records a confirmed check of `user` at `start`, as a valid refresh does.
    private func confirm(_ session: HFRSession, user: String, start: ContinuousClock.Instant) async {
        await session.recordConfirmedCheck(
            identity: user, loginGeneration: await session.loginGeneration, epoch: await session.confirmedCheckEpoch,
            start: start
        )
    }

    @Test("An md_user set by a response, another account's or HFR's logout marker, ends the confirmed check",
          arguments: ["user3", "deleted"])
    func identitySetByAResponseIsChecked(value: String) async throws {
        let server = try LoopbackServer { _ in ServerReply(headers: ["Set-Cookie": "md_user=\(value); Path=/"]) }
        defer { server.stop() }
        let session = makeSession(user: "user2")
        let start = ContinuousClock.now
        await confirm(session, user: "user2", start: start)
        #expect(await session.holdsRecentConfirmedCheck(at: start, window: window, now: Date()))
        _ = try await session.send(.get(server.baseURL.appending(path: "forum1.php")))
        #expect(await !session.holdsRecentConfirmedCheck(at: start, window: window, now: Date()))
    }

    @Test("A check that started before a drop records nothing; one that started after it does")
    func dropFencesChecksInFlight() async {
        let session = makeSession(user: "user2")
        let start = ContinuousClock.now
        let before = await session.confirmedCheckEpoch
        await session.clearConfirmedCheck()
        await session.recordConfirmedCheck(
            identity: "user2", loginGeneration: await session.loginGeneration, epoch: before, start: start
        )
        #expect(await session.confirmedCheck == nil)
        await confirm(session, user: "user2", start: start)
        #expect(await session.holdsRecentConfirmedCheck(at: start, window: window, now: Date()))
    }
}
