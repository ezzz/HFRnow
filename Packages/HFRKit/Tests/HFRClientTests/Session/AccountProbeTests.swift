// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRClient
@testable import HFRNetwork

/// #1550: the one page read in a probe seeded from the account's cookies, with HFR's stale-session verdict, that
/// `MPUnreadPoll`, `FlaggedTopicsPoll` and `RESTFlagBucketClient` share (LOT-047, #383). The account is restricted to the
/// loopback host and every probe is scripted, so no test can reach HFR (LESSONS 56).
@Suite("Account probe")
struct AccountProbeTests {
    private static let homeURL = URL(string: "https://forum.hardware.fr/") ?? URL(fileURLWithPath: "/")
    private static let flagsURL = URL(string: "https://forum.hardware.fr/forum1f.php?owntopic=1") ?? homeURL
    private static let expiry = Date().addingTimeInterval(86_400)
    private static let loopback = SessionHostPolicy.exactHost("127.0.0.1")

    private static func cookie(_ name: String, _ value: String) -> StoredCookie {
        StoredCookie(name: name, value: value, domain: ".hardware.fr", path: "/", expiresDate: expiry)
    }

    /// The jar of `R70a`'s meta, in a session that may only contact the loopback host.
    private static func account() -> HFRSession {
        HFRSession(
            cookies: [cookie("md_user", "user2"), cookie("md_passs", "stalepass"), cookie("md_id", "900002")],
            hashCheck: nil, now: Date(), configuration: .ephemeral, hosts: loopback
        )
    }

    /// A source whose probes are `transport`, recording the cookies each was seeded with.
    private static func source(_ account: HFRSession, _ transport: MockTransport, seeds: Seeds = Seeds()) -> AccountProbe.Source {
        AccountProbe.Source(account: account, makeProbe: { seeds.add($0); return transport })
    }

    final class Seeds: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [[String]] = []
        func add(_ cookies: [StoredCookie]) { lock.lock(); all.append(cookies.map { "\($0.name)=\($0.value)" }.sorted()); lock.unlock() }
        var values: [[String]] { lock.lock(); defer { lock.unlock() }; return all }
    }

    @Test("A logged-in page is the answer as sent, served in place, with no verdict; the account is left as it was")
    func loggedInPage() async throws {
        let account = Self.account()
        let before = await account.cookies()
        let reply = try Capture.response("R02-home-logged-in-unread-mp", url: Self.homeURL)
        let transport = MockTransport(replies: [.success(reply)])
        let seeds = Seeds()
        let probe = await Self.source(account, transport, seeds: seeds).open()

        let answer = try await probe.read(.get(Self.homeURL))
        #expect(answer.staleSession == nil)
        #expect(answer.expiry == nil)
        #expect(answer.isServedInPlace)
        #expect(answer.page == RawPage(response: reply))
        #expect(answer.response == reply)
        #expect(await transport.requests.map(\.url) == [Self.homeURL])
        #expect(seeds.values == [["md_id=900002", "md_passs=stalepass", "md_user=user2"]])
        #expect(await account.cookies() == before)
    }

    @Test("HFR's stale-session page to the account's current cookies is an expiry, and writes no cookie", arguments: [
        ("R70a-home-stale-session", homeURL), ("R70b-favourites-owntopic1-stale-session", flagsURL)
    ])
    func stalePageIsExpired(_ capture: String, _ url: URL) async throws {
        let account = Self.account()
        let before = await account.cookies()
        let transport = MockTransport(replies: [.success(try Capture.response(capture, url: url))])
        let probe = await Self.source(account, transport).open()

        let answer = try await probe.read(.get(url))
        #expect(answer.staleSession == .expired(.credentialsRefused))
        #expect(answer.expiry == .credentialsRefused)
        #expect(await account.cookies() == before)
        #expect(await account.hashCheck == nil)
    }

    @Test("A login adopted while the stale answer was in flight gets no verdict, and the page stays readable")
    func sessionChangedMeanwhile() async throws {
        let account = Self.account()
        let page = try Capture.response("R70a-home-stale-session", url: Self.homeURL)
        let login = [Self.cookie("md_user", "user2"), Self.cookie("md_passs", "loginpass"), Self.cookie("md_id", "900002")]
        let transport = MockTransport { _ async throws(NetworkError) -> HTTPResponse in
            try? await account.adoptLogin(cookies: login, hashCheck: "newhash", now: Date())
            return page
        }
        let probe = await Self.source(account, transport).open()

        let answer = try await probe.read(.get(Self.homeURL))
        #expect(answer.staleSession == .unconfirmed(.sessionChanged))
        #expect(answer.expiry == nil)
        #expect(answer.page == RawPage(response: page))
        #expect(await account.cookies().first { $0.name == "md_passs" }?.value == "loginpass")
    }

    @Test("The stale page served elsewhere, or with a redirect status, is no verdict and not served in place")
    func notInPlace() async throws {
        let other = URL(string: "https://forum.hardware.fr/user/editprofil.php?config=hfr.inc&page=1") ?? Self.homeURL
        for reply in [
            try Capture.response("R70a-home-stale-session", url: other),
            try Capture.response("R70a-home-stale-session", url: Self.homeURL, status: 302)
        ] {
            let probe = await Self.source(Self.account(), MockTransport(replies: [.success(reply)])).open()
            let answer = try await probe.read(.get(Self.homeURL))
            #expect(answer.staleSession == nil)
            #expect(!answer.isServedInPlace)
        }
    }

    @Test("One open seeds one probe: two reads go through it with the same seed")
    func oneSeedForTwoReads() async throws {
        let reply = try Capture.response("R10-favourites-owntopic1", url: Self.flagsURL)
        let transport = MockTransport(replies: [.success(reply), .success(reply)])
        let seeds = Seeds()
        let probe = await Self.source(Self.account(), transport, seeds: seeds).open()
        _ = try await probe.read(.get(Self.flagsURL))
        _ = try await probe.read(.get(Self.flagsURL))
        #expect(seeds.values.count == 1)
        #expect(await transport.requests.count == 2)
    }

    @Test("A cancelled task sends nothing; a transport failure is thrown as is")
    func failures() async throws {
        let transport = MockTransport(replies: [.failure(.offline)])
        let probe = await Self.source(Self.account(), transport).open()
        await #expect(throws: NetworkError.offline) { try await probe.read(.get(Self.homeURL)) }

        let idle = MockTransport(replies: [])
        let cancelled = await Self.source(Self.account(), idle).open()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await cancelled.read(.get(Self.homeURL))
        }
        await #expect(throws: NetworkError.cancelled) { try await task.value }
        #expect(await idle.requests.isEmpty)
    }

    @Test("Without a test factory, the probe is a fresh session with the account's host policy and cookies (built, never sent)")
    func defaultProbeKeepsTheHostPolicy() async {
        let source = AccountProbe.Source(account: Self.account(), makeProbe: nil)
        let probe = source.transport(cookies: [Self.cookie("md_user", "user1")]) as? HFRSession
        #expect(await probe?.hosts == Self.loopback)
        #expect(await probe?.cookies().map { "\($0.name)=\($0.value)" } == ["md_user=user1"])
    }
}
