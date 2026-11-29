import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import HFRNetwork

/// Runs `URLSessionTransport` against a loopback server: real sockets, no external network.
struct URLSessionTransportTests {
    private func makeServer(_ route: @escaping LoopbackServer.Route) throws -> LoopbackServer {
        try LoopbackServer(route: route)
    }

    /// `sessionTimeout` is the session's own limit (corelibs' default is 60 s). A test of the idle watcher sets it far above
    /// anything the test waits for, so without the watcher the request cannot end by itself and the test's time limit fails it.
    private func makeTransport(sessionTimeout: TimeInterval? = nil) -> URLSessionTransport {
        // Ignore proxy environment variables: the target is 127.0.0.1.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        if let sessionTimeout { configuration.timeoutIntervalForRequest = sessionTimeout }
        return URLSessionTransport(session: URLSession(configuration: configuration))
    }

    @Test func returnsStatusHeadersBodyAndURL() async throws {
        let server = try makeServer { _ in
            ServerReply(headers: ["Content-Type": "text/html; charset=utf-8"], body: Data("é".utf8))
        }
        defer { server.stop() }
        let response = try await makeTransport().send(.get(server.baseURL.appending(path: "a")))
        #expect(response.statusCode == 200)
        #expect(response.headers["content-type"] == "text/html; charset=utf-8")
        #expect(response.decodedText().text == "é")
        #expect(response.url.path == "/a")
    }

    @Test func sendsMethodHeadersAndEncodedBody() async throws {
        let server = try makeServer { _ in ServerReply() }
        defer { server.stop() }
        var request = HTTPRequest.post(server.baseURL.appending(path: "post"), form: FormBody([("p", "é & +")]))
        request.headers["X-Test"] = "1"
        _ = try await makeTransport().send(request)
        let seen = try #require(server.requests.first)
        #expect(seen.method == "POST")
        #expect(seen.headers["x-test"] == "1")
        #expect(seen.headers["content-type"] == FormBody.contentType)
        #expect(seen.body == Data("p=%C3%A9+%26+%2B".utf8))
    }

    @Test(arguments: [404, 500])
    func errorStatusBecomesTypedError(code: Int) async throws {
        let server = try makeServer { _ in ServerReply(status: code, body: Data("page".utf8)) }
        defer { server.stop() }
        let target = server.baseURL.appending(path: "x")
        await #expect(throws: NetworkError.httpStatus(code: code, url: target)) { try await makeTransport().send(.get(target)) }
        // The raw call still exposes the error page for callers that need it.
        let raw = try await makeTransport().perform(.get(target))
        #expect(raw.statusCode == code)
        #expect(raw.body == Data("page".utf8))
    }

    @Test func followedRedirectReportsFinalURL() async throws {
        let server = try makeServer { request in
            request.path == "/start"
                ? ServerReply(status: 301, headers: ["Location": "/hfr/final.htm"])  // relative, like HFR
                : ServerReply(body: Data("done".utf8))
        }
        defer { server.stop() }
        let response = try await makeTransport().send(.get(server.baseURL.appending(path: "start")))
        #expect(response.statusCode == 200)
        #expect(response.url.path == "/hfr/final.htm")
        #expect(response.body == Data("done".utf8))
        #expect(server.requests.map(\.path) == ["/start", "/hfr/final.htm"])
    }

    @Test func noFollowReturnsTheRedirectWithItsLocationAndNeverFetchesIt() async throws {
        let server = try makeServer { request in
            request.path == "/search"
                ? ServerReply(status: 302, headers: ["Location": "/result?x=1"])
                : ServerReply(body: Data("followed".utf8))
        }
        defer { server.stop() }
        let form = FormBody([("word", "é")])
        let response = try await makeTransport().send(
            .post(server.baseURL.appending(path: "search"), form: form, redirectPolicy: .doNotFollow)
        )
        #expect(response.statusCode == 302)
        #expect(response.redirectLocation?.path == "/result")
        #expect(response.redirectLocation?.query == "x=1")
        #expect(server.requests.map(\.path) == ["/search"])
    }

    @Test func noFollowPassesThroughAnAnswerWithoutLocation() async throws {
        let server = try makeServer { _ in ServerReply(body: Data("no result".utf8)) }
        defer { server.stop() }
        let response = try await makeTransport().send(.get(server.baseURL, redirectPolicy: .doNotFollow))
        #expect(response.statusCode == 200)
        #expect(response.redirectLocation == nil)
    }

    @Test(.timeLimit(.minutes(3))) func silentServerTimesOut() async throws {
        let server = try makeServer { _ in ServerReply(hangs: true) }
        defer { server.stop() }
        let transport = makeTransport(sessionTimeout: 3600)
        let url = server.baseURL
        await #expect(throws: NetworkError.timedOut) { try await transport.send(.get(url, timeout: 0.5)) }
    }

    /// #683: the presets of legacy 4.0.x at `2fe43da3` (`Classes/Constants.h:70-72`, `ObjCForumSearchWorker.m:8`,
    /// `MPBackgroundService.swift:86`), all idle limits; only global search also caps the whole transfer.
    @Test func presetsAreLegacyAt2fe43da3() {
        #expect(RequestTimeout.standard == 10)
        #expect(RequestTimeout.topicSearch == 10)
        #expect(RequestTimeout.globalSearch == 10)
        #expect(RequestTimeout.globalSearchTotal == 10)
        #expect(RequestTimeout.background == 5)
        #expect(HTTPRequest.get(URL(fileURLWithPath: "/")).totalTimeout == nil)
    }

    /// #683: `timeout` is an idle limit (legacy `URLRequest.timeoutInterval`, `Classes/Constants.h:70-72` @ 2fe43da3): an answer that
    /// keeps flowing is not cut, though it takes longer than the limit.
    @Test func slowButFlowingAnswerIsNotCutByTheIdleLimit() async throws {
        let server = try makeServer { _ in
            ServerReply(body: Data(String(repeating: "x", count: 8).utf8), dripChunks: 8, dripInterval: 0.25)
        }
        defer { server.stop() }
        let response = try await makeTransport().send(.get(server.baseURL, timeout: 0.8))
        #expect(response.body.count == 8)
    }

    @Test(.timeLimit(.minutes(3))) func answerThatStallsAfterItsFirstBytesFailsAtTheIdleLimit() async throws {
        let server = try makeServer { _ in
            // One piece, then silence until the client closes: only the idle limit ends this request (the session's own
            // limit is an hour, so without the watcher the time limit of the test fails it).
            ServerReply(body: Data(String(repeating: "x", count: 8).utf8), dripChunks: 8, stallsAfterFirstChunk: true)
        }
        defer { server.stop() }
        let transport = makeTransport(sessionTimeout: 3600)
        let url = server.baseURL
        await #expect(throws: NetworkError.timedOut) { try await transport.send(.get(url, timeout: 0.6)) }
    }

    /// Global search also caps the whole transfer (legacy `timeoutIntervalForResource`, `ObjCForumSearchWorker.m:131-132`).
    @Test func totalTimeoutCutsAnAnswerThatKeepsFlowing() async throws {
        let server = try makeServer { _ in
            ServerReply(body: Data(String(repeating: "x", count: 12).utf8), dripChunks: 12, dripInterval: 0.25)
        }
        defer { server.stop() }
        let request = HTTPRequest(url: server.baseURL, timeout: 0.8, totalTimeout: 1.0)
        await #expect(throws: NetworkError.timedOut) { try await makeTransport().send(request) }
    }

    @Test func cancellingTheTaskThrowsCancelled() async throws {
        let server = try makeServer { _ in ServerReply(hangs: true) }
        defer { server.stop() }
        let transport = makeTransport()
        let url = server.baseURL
        let task = Task { try await transport.send(.get(url, timeout: 10)) }
        try await Task.sleep(for: .milliseconds(300))
        task.cancel()
        await #expect(throws: NetworkError.cancelled) { try await task.value }
    }

    @Test func refusedConnectionIsATransportError() async throws {
        do {
            _ = try await makeTransport().send(.get(RefusingPort.baseURL))
            Issue.record("expected a failure")
        } catch {
            if case .transport = error { return }
            Issue.record("unexpected \(error)")
        }
    }

    @Test(arguments: [
        (URLError.Code.timedOut, NetworkError.timedOut),
        (.notConnectedToInternet, .offline),
        (.dataNotAllowed, .offline),
        (.cancelled, .cancelled),
        (.cannotConnectToHost, .transport(code: URLError.cannotConnectToHost.rawValue))
    ])
    func mapsURLErrors(code: URLError.Code, expected: NetworkError) {
        #expect(URLSessionTransport.map(URLError(code)) == expected)
        #expect(URLSessionTransport.map(CancellationError()) == .cancelled)
    }

    @Test func rejectsNonHTTPSchemesWithoutSending() async throws {
        let ftp = try #require(URL(string: "ftp://forum.hardware.fr/"))
        await #expect(throws: NetworkError.invalidRequest(reason: "URL scheme must be http or https")) {
            try await makeTransport().send(.get(ftp))
        }
    }

    @Test func aBodyWithinTheLimitIsReturned() async throws {
        let server = try makeServer { _ in ServerReply(body: Data(count: 1_000), omitsContentLength: true) }
        defer { server.stop() }
        var request = HTTPRequest.get(server.baseURL.appending(path: "ok"))
        request.maximumBodyBytes = 1_000
        let response = try await makeTransport().send(request)
        #expect(response.body.count == 1_000)
    }

    /// The cap is exact through the real transport: a body of `limit` bytes passes, one more byte is refused, an empty body is empty
    /// (#1506), announced by `Content-Length` or streamed until the connection closes.
    @Test(arguments: [false, true])
    func theLimitIsExactAtTheBoundaries(streamed: Bool) async throws {
        let limit = 40_000
        for (size, accepted) in [(0, true), (limit, true), (limit + 1, false)] {
            let server = try makeServer { _ in ServerReply(body: Data(count: size), omitsContentLength: streamed) }
            defer { server.stop() }
            var request = HTTPRequest.get(server.baseURL.appending(path: "edge"))
            request.maximumBodyBytes = limit
            if accepted {
                let response = try await makeTransport().send(request)
                #expect(response.body.count == size)
            } else {
                await #expect(throws: NetworkError.invalidResponse) { try await makeTransport().send(request) }
            }
        }
    }

    #if !DEBUG && !canImport(FoundationNetworking)
    /// Release on Apple only (#1506): reading under a cap cost about 35 times the same body without one (one `Data.append` per
    /// byte), now about 5 times (measured on loopback, 10 MB); the bound leaves room for a loaded machine.
    @Test func aCappedBodyCostsAFewTimesAnUncappedOne() async throws {
        let size = 10_000_000
        let server = try makeServer { _ in ServerReply(body: Data(count: size)) }
        defer { server.stop() }
        let transport = makeTransport()
        let uncapped = HTTPRequest.get(server.baseURL.appending(path: "big"))
        var capped = uncapped
        capped.maximumBodyBytes = size
        _ = try await transport.send(uncapped)
        _ = try await transport.send(capped)
        let clock = ContinuousClock()
        var plain: [Duration] = []
        var limited: [Duration] = []
        for _ in 0..<7 {
            let start = clock.now
            _ = try await transport.send(uncapped)
            plain.append(clock.now - start)
            let startCapped = clock.now
            _ = try await transport.send(capped)
            limited.append(clock.now - startCapped)
        }
        plain.sort()
        limited.sort()
        #expect(limited[3] < plain[3] * 12)
    }
    #endif

    /// An announced size above the limit, and a streamed body that grows past it, are both refused.
    @Test(arguments: [false, true])
    func aBodyPastTheLimitIsRefused(streamed: Bool) async throws {
        let server = try makeServer { _ in ServerReply(body: Data(count: 300_000), omitsContentLength: streamed) }
        defer { server.stop() }
        var request = HTTPRequest.get(server.baseURL.appending(path: "big"))
        request.maximumBodyBytes = 100_000
        await #expect(throws: NetworkError.invalidResponse) { try await makeTransport().send(request) }
    }
}
