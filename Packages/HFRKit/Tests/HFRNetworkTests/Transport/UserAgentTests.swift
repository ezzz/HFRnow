// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HFRModels
import Testing
@testable import HFRNetwork

/// #1059: every transport sends the one User-Agent the app handed over. Loopback only, nothing reaches the forum.
///
/// The value is process-wide, so every test uses the same constant: tests running in parallel then never see another
/// value, whichever sets it first.
struct UserAgentTests {
    static let agent = "HFRBeta/1.2.3 (iOS 26.1; dev)"

    private static func proxyless() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        return configuration
    }

    private static func agentSeen(by server: LoopbackServer, at path: String) -> String? {
        server.requests.last { $0.path == path }?.headers["user-agent"]
    }

    @Test func anAccountSessionSendsIt() async throws {
        UserAgent.use(Self.agent)
        let server = try LoopbackServer { _ in ServerReply() }
        defer { server.stop() }
        let session = HFRSession(
            cookies: [], hashCheck: nil, now: Date(), configuration: Self.proxyless(), hosts: .exactHost("127.0.0.1")
        )
        _ = try await session.send(.get(server.baseURL.appending(path: "account")))
        _ = try await session.send(.get(server.baseURL.appending(path: "account/nofollow"), redirectPolicy: .doNotFollow))
        #expect(Self.agentSeen(by: server, at: "/account") == Self.agent)
        #expect(Self.agentSeen(by: server, at: "/account/nofollow") == Self.agent)
    }

    @Test func aProbeSendsIt() async throws {
        UserAgent.use(Self.agent)
        let server = try LoopbackServer { _ in ServerReply() }
        defer { server.stop() }
        let account = HFRSession(
            cookies: [], hashCheck: nil, now: Date(), configuration: Self.proxyless(), hosts: .exactHost("127.0.0.1")
        )
        let probe = account.probe(cookies: [], now: Date())
        _ = try await probe.send(.get(server.baseURL.appending(path: "probe")))
        #expect(Self.agentSeen(by: server, at: "/probe") == Self.agent)
    }

    @Test func theAnonymousTransportSendsIt() async throws {
        UserAgent.use(Self.agent)
        let server = try LoopbackServer { _ in ServerReply() }
        defer { server.stop() }
        let anonymous = AnonymousTransport(configuration: Self.proxyless())
        _ = try await anonymous.send(.get(server.baseURL.appending(path: "anon")))
        _ = try await anonymous.send(.get(server.baseURL.appending(path: "anon/nofollow"), redirectPolicy: .doNotFollow))
        #expect(Self.agentSeen(by: server, at: "/anon") == Self.agent)
        #expect(Self.agentSeen(by: server, at: "/anon/nofollow") == Self.agent)
    }

    @Test func aBareURLSessionTransportSendsIt() async throws {
        UserAgent.use(Self.agent)
        let server = try LoopbackServer { _ in ServerReply() }
        defer { server.stop() }
        let transport = URLSessionTransport(session: URLSession(configuration: Self.proxyless()))
        _ = try await transport.send(.get(server.baseURL.appending(path: "bare")))
        #expect(Self.agentSeen(by: server, at: "/bare") == Self.agent)
    }

    @Test func aHeaderOnTheRequestDoesNotReplaceIt() async throws {
        UserAgent.use(Self.agent)
        let server = try LoopbackServer { _ in ServerReply() }
        defer { server.stop() }
        let anonymous = AnonymousTransport(configuration: Self.proxyless())
        _ = try await anonymous.send(.get(server.baseURL.appending(path: "override"), headers: ["user-agent": "Other/9"]))
        _ = try await anonymous.send(.get(server.baseURL.appending(path: "override2"), headers: ["User-Agent": "Other/9"]))
        #expect(Self.agentSeen(by: server, at: "/override") == Self.agent)
        #expect(Self.agentSeen(by: server, at: "/override2") == Self.agent)
    }

    @Test func everyConfigurationCarriesIt() {
        UserAgent.use(Self.agent)
        #expect(AnonymousTransport.cookieless(.ephemeral).httpAdditionalHeaders?["User-Agent"] as? String == Self.agent)
        #expect(URLSessionTransport.makeDefaultSession().configuration.httpAdditionalHeaders?["User-Agent"] as? String == Self.agent)
        let connection = SessionConnection(configuration: .ephemeral, hosts: .forum)
        #expect(connection.urlSession.configuration.httpAdditionalHeaders?["User-Agent"] as? String == Self.agent)
        connection.invalidate()
    }

    @Test func onlyPrintableASCIIIsAccepted() {
        #expect(UserAgent.isValid(Self.agent))
        for bad in ["", " ", " HFRBeta/1", "HFRBeta/1 ", "HFR\u{3B2}/1", "HFRBeta/1\r\nX: y", "HFRBeta/1\t(iOS)"] {
            #expect(!UserAgent.isValid(bad), "\(bad.debugDescription)")
        }
        #expect(UserAgent.use("HFR\u{3B2}/1") == false)
        #expect(UserAgent.current != "HFR\u{3B2}/1")
    }
}
