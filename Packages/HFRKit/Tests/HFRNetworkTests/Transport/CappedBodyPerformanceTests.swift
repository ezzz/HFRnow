// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import HFRNetwork

/// Opt-in timing check (#1506), kept out of the default run because a timing ratio is not reliable on a shared runner.
/// Release builds on Apple only (a Debug build is not representative, and corelibs reads a capped body in one piece):
///
///     HFR_PERF_TESTS=1 swift test -c release -Xswiftc -enable-testing --filter CappedBodyPerformanceTests
///
/// Reading under a cap cost about 35 times the same 10 MB body without one (one `Data.append` per byte); it now costs about
/// 5 times (loopback, 2026-11-29). The bound leaves room for a loaded machine. `.serialized` keeps it from sharing the CPU with
/// another test of this suite.
@Suite(.serialized)
struct CappedBodyPerformanceTests {
    private static var isEnabled: Bool {
        #if DEBUG || canImport(FoundationNetworking)
        return false
        #else
        return ProcessInfo.processInfo.environment["HFR_PERF_TESTS"] == "1"
        #endif
    }

    @Test(.enabled(if: CappedBodyPerformanceTests.isEnabled))
    func aCappedBodyCostsAFewTimesAnUncappedOne() async throws {
        let size = 10_000_000
        let server = try LoopbackServer { _ in ServerReply(body: Data(count: size)) }
        defer { server.stop() }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        let transport = URLSessionTransport(session: URLSession(configuration: configuration))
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
}
