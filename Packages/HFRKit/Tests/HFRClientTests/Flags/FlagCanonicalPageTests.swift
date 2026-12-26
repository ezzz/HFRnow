// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HFRModels
@testable import HFRNetwork
import Testing
@testable import HFRClient

/// #1504: « Ajouter aux favoris » and the read mark read the row's last page. A list row carries that page's canonical link
/// (`TopicSummary.lastPagePath`, `sujetCase4`), so the page is asked at that path with the page changed (#1394): one request
/// on the wire instead of the `forum2.php` 301 first. Any link that is not a canonical page of the topic leaves the request
/// as it was. The scripted session replays captures (R21 for the page, P03a for the write); no request is sent to HFR.
@Suite("Row's last page asked at its canonical path (#1504)")
struct FlagCanonicalPageTests {
    static let cuisine = TopicID(category: .forum(13), topic: 28563)
    static let token = "fake-token-0123"
    /// The row's last-page link, as a logged-in list prints it (the canonical shape of `R21`'s own URL, with page 7).
    static let lastPage = "/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_7.htm"
    static let canonicalRequest = "https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_7.htm"

    /// Row links that are not a canonical page of topic 28563 on the forum origin: the request stays `forum2.php`.
    static let notCanonical: [String?] = [
        nil, "", "/forum2.php?config=hfr.inc&cat=13&post=28563&page=7&p=1#t1",
        "/hfr/Discussions/Cuisine/pizza-maison-sujet_99_7.htm", "/hfr/Discussions/Cuisine/sujet_28563_7.htm",
        "https://other.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_7.htm",
        "//other.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_7.htm",
        "/hfr/Discussions/../Cuisine/pizza-maison-sujet_28563_7.htm"
    ]

    private static func forum2() throws -> String {
        try HFREndpoint.topicPage(topic: cuisine, page: 7).url.absoluteString
    }

    // MARK: - Read mark

    @Test("The read mark asks page 7 at the row's canonical path: 1 request on the wire, forum2.php cost 2")
    func markReadIsOneRequest() async throws {
        let session = ScriptedFlagSession([try FlagCapture.page("R21")])
        _ = try await TopicFlagFlow().markRead(Self.cuisine, page: 7, lastPagePath: Self.lastPage, through: session)
        let requests = await session.requests
        #expect(requests.map(\.url.absoluteString) == [Self.canonicalRequest])
        #expect(WireRequests.count(requests) == 1)
        #expect(requests.first?.method == .get && requests.first?.redirectPolicy == .follow)
    }

    @Test("A row link that is not a canonical page of the topic leaves the read mark's request as it was", arguments: notCanonical)
    func markReadFallsBack(path: String?) async throws {
        let session = ScriptedFlagSession([try FlagCapture.page("R21")])
        _ = try await TopicFlagFlow().markRead(Self.cuisine, page: 7, lastPagePath: path, through: session)
        let requests = await session.requests
        #expect(requests.map(\.url.absoluteString) == [try Self.forum2()])
        #expect(WireRequests.count(requests) == 2)
    }

    // MARK: - Favourite added from a list

    @Test("Adding a favourite reads page 7 at the row's canonical path, then the write: 2 requests on the wire, not 3")
    func addFavoriteIsTwoRequests() async throws {
        let session = ScriptedFlagSession([try FlagCapture.page("R21"), try FlagCapture.page("P03a")], hashCheck: Self.token)
        let result = try await TopicFlagFlow().addFavorite(
            Self.cuisine, fromLastMessageOfPage: 7, lastPagePath: Self.lastPage, through: session, after: { .valid }
        )
        #expect(result.message == "Favori positionné avec succès")
        let requests = await session.requests
        #expect(requests.count == 2)
        #expect(requests.first?.url.absoluteString == Self.canonicalRequest)
        #expect(requests.last?.url.path == "/user/addflag.php")
        #expect(WireRequests.count(requests) == 2)
    }

    @Test("A row link that is not a canonical page of the topic leaves the add's page request as it was", arguments: notCanonical)
    func addFavoriteFallsBack(path: String?) async throws {
        let session = ScriptedFlagSession([try FlagCapture.page("R21"), try FlagCapture.page("P03a")], hashCheck: Self.token)
        _ = try await TopicFlagFlow().addFavorite(
            Self.cuisine, fromLastMessageOfPage: 7, lastPagePath: path, through: session, after: { .valid }
        )
        let requests = await session.requests
        #expect(requests.first?.url.absoluteString == (try Self.forum2()))
        #expect(WireRequests.count(requests) == 3)
    }

    @Test("forumURL keeps only a path on the forum origin")
    func forumURL() {
        #expect(HFREndpoint.forumURL(path: Self.lastPage)?.absoluteString == Self.canonicalRequest)
        #expect(HFREndpoint.forumURL(path: "//other.hardware.fr/x") == nil)
        #expect(HFREndpoint.forumURL(path: "https://forum.hardware.fr/x") == nil)
        #expect(HFREndpoint.forumURL(path: "") == nil)
    }

    // MARK: - Public entry

    @Test("The public entry point hands the row's last-page link to the request: the real session is asked the canonical path")
    func publicMarkReadReachesTheRequest() async throws {
        let topic = TopicID(category: .forum(13), topic: 7_150_401)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingProtocol.self]
        let session = HFRSession(cookies: [], hashCheck: nil, now: Date(), configuration: configuration, hosts: .forum)
        let path = "/hfr/Discussions/Cuisine/pizza-maison-sujet_7150401_9.htm"
        // The recorded answer is not a topic page: the mark is not confirmed, only the request matters.
        _ = try? await TopicFlagFlow().markRead(topic, page: 4, lastPagePath: path, in: session)
        _ = try? await TopicFlagFlow().markRead(topic, page: 4, in: session)
        let urls = RecordingProtocol.urls(containing: "7150401")
        #expect(urls == [
            "https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_7150401_4.htm",
            try HFREndpoint.topicPage(topic: topic, page: 4).url.absoluteString
        ])
    }

    @Test("The public add, through the session check, asks the row's canonical path: the gate keeps lastPagePath")
    func publicAddFavoriteReachesTheRequest() async throws {
        let topic = TopicID(category: .forum(13), topic: 7_150_402)
        let fixture = WindowFixture()
        let factory = ProbeFactory(try fixture.step(user: "user1"))
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingProtocol.self]
        let session = HFRSession(
            cookies: fixture.identity("user1"), hashCheck: Self.token, now: fixture.start, configuration: configuration, hosts: .forum
        )
        let path = "/hfr/Discussions/Cuisine/pizza-maison-sujet_7150402_9.htm"
        // The recorded page holds no addflag link: the add fails after the page read, only that read's URL matters.
        _ = try? await TopicFlagFlow(refresh: fixture.refresh(factory))
            .addFavorite(topic, fromLastMessageOfPage: 4, lastPagePath: path, in: session)
        #expect(factory.probes.count == 1)
        #expect(RecordingProtocol.urls(containing: "7150402") == [
            "https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_7150402_4.htm"
        ])
    }
}

/// Answers every request with an empty page and remembers its URL, so a real `HFRSession` can be observed without a network.
private final class RecordingProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var recorded: [String] = []

    static func urls(containing marker: String) -> [String] {
        lock.withLock { recorded.filter { $0.contains(marker) } }
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        if let url = request.url { Self.lock.withLock { Self.recorded.append(url.absoluteString) } }
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("<html></html>".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
