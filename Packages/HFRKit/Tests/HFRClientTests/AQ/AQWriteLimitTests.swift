// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Synchronization
import Testing
@testable import HFRClient
@testable import HFRNetwork

/// #1066: at most 2 AQ writes in any 90 s, one short of the AQ service's anti-flood ban (HFR-PROTOCOL §8).
@Suite("AQ write limit")
struct AQWriteLimitTests {
    /// A clock the test moves by hand.
    final class Clock: Sendable {
        private let instant = Mutex(1_000.0)
        var now: Double { instant.withLock { $0 } }
        func advance(_ seconds: Double) { instant.withLock { $0 += seconds } }
    }

    @Test("the server's ban needs 3 AQs in 60 s: the client stops at 2, over a window that covers a stalled write")
    func limitStaysUnderTheBan() {
        #expect(AQWriteLimit.maximumWrites == 2)
        #expect(AQWriteLimit.window >= 60 + AQClient.createTimeout + 10)
    }

    @Test("two writes pass, the third within the window is refused with the wait until the oldest leaves it")
    func thirdWriteInTheWindowIsRefused() {
        let clock = Clock()
        let limit = AQWriteLimit { clock.now }
        #expect(limit.reserve() == nil)
        clock.advance(10)
        #expect(limit.reserve() == nil)
        clock.advance(20)
        #expect(limit.reserve() == 60)
    }

    @Test("a refused write is not counted: the next one is allowed as soon as the oldest leaves the window")
    func refusalIsNotCounted() {
        let clock = Clock()
        let limit = AQWriteLimit { clock.now }
        #expect(limit.reserve() == nil)
        clock.advance(10)
        #expect(limit.reserve() == nil)
        clock.advance(79.999)
        #expect(limit.reserve() != nil)
        clock.advance(0.001)
        // The first write is a whole window behind: one more passes, the second write still counts.
        #expect(limit.reserve() == nil)
        #expect(limit.reserve() == 10)
    }

    @Test("a stalled write the server dates up to the timeout later still keeps the next pair one short of the ban")
    func stalledWriteKeepsTheMargin() {
        // A leaves at 0 s and lands at 6 s, B leaves at 5.5 s: the server counts both until 66 s and 65.5 s.
        let clock = Clock()
        let limit = AQWriteLimit { clock.now }
        #expect(limit.reserve() == nil)
        clock.advance(5.5)
        #expect(limit.reserve() == nil)
        // A third write before 66 s would be the third AQ under 60 s old on the server.
        clock.advance(60.5)
        #expect(limit.reserve() != nil)
    }

    @Test("create over the limit throws tooSoon and sends nothing; creations and additions share the limit")
    func createOverTheLimitSendsNothing() async throws {
        let clock = Clock()
        let body = try AQClientTests.capture("T50-aq-create-answer.txt")
        let transport = MockTransport { request async throws(NetworkError) -> HTTPResponse in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": "text/plain;charset=UTF-8"], url: request.url, body: body)
        }
        let client = AQClient(
            configuration: try AQConfiguration(baseURL: AQClientTests.base), transport: transport,
            writeLimit: AQWriteLimit { clock.now }
        )
        try await client.create(AQCreateTests.report())
        try await client.create(AQCreateTests.report(existingAlertID: 7))
        clock.advance(15)
        await #expect(throws: AQCreateError.tooSoon(retryAfter: 75)) {
            try await client.create(AQCreateTests.report())
        }
        #expect(await transport.requests.count == 2)
    }

    @Test("an unconfirmed write counts: it may have been recorded")
    func unconfirmedWriteCounts() async throws {
        let clock = Clock()
        let transport = MockTransport { request async throws(NetworkError) -> HTTPResponse in
            HTTPResponse(statusCode: 200, headers: [:], url: request.url, body: Data())
        }
        let client = AQClient(
            configuration: try AQConfiguration(baseURL: AQClientTests.base), transport: transport,
            writeLimit: AQWriteLimit { clock.now }
        )
        for _ in 0..<2 {
            await #expect(throws: AQCreateError.unconfirmed(.unrecognizedAnswer(statusCode: 200, code: nil))) {
                try await client.create(AQCreateTests.report())
            }
        }
        await #expect(throws: AQCreateError.tooSoon(retryAfter: 90)) {
            try await client.create(AQCreateTests.report())
        }
        #expect(await transport.requests.count == 2)
    }

    @Test("an invalid report is refused before the limit and does not count")
    func invalidReportDoesNotCount() async throws {
        let (client, transport) = try AQCreateTests.created()
        for _ in 0..<3 {
            await #expect(throws: AQCreateError.invalidReport(.missing(.title))) {
                try await client.create(AQCreateTests.report(title: " "))
            }
        }
        try await client.create(AQCreateTests.report())
        try await client.create(AQCreateTests.report())
        #expect(await transport.requests.count == 2)
    }

    @Test("a create cancelled before it is sent does not count")
    func cancelledCreateDoesNotCount() async throws {
        let (client, transport) = try AQCreateTests.created()
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await client.create(AQCreateTests.report())
        }
        await #expect(throws: AQCreateError.cancelled) { try await cancelled.value }
        try await client.create(AQCreateTests.report())
        try await client.create(AQCreateTests.report())
        #expect(await transport.requests.count == 2)
    }

    /// Bracketed by the same system clock, so a loaded runner changes nothing: any other unit falls outside.
    @Test("the default clock counts in seconds (#1119)")
    func defaultClockCountsInSeconds() async throws {
        let clock = ContinuousClock()
        let outerStart = clock.now
        let first = AQWriteLimit.deviceSeconds()
        let innerStart = clock.now
        try await Task.sleep(for: .milliseconds(50))
        let inner = innerStart.duration(to: clock.now) / .seconds(1)
        let elapsed = AQWriteLimit.deviceSeconds() - first
        let outer = outerStart.duration(to: clock.now) / .seconds(1)
        #expect(inner <= elapsed && elapsed <= outer, "\(inner) <= \(elapsed) <= \(outer)")
    }

    @Test("every client shares the device's limit by default")
    func clientsShareTheDeviceLimit() throws {
        let client = AQClient(configuration: try AQConfiguration(baseURL: AQClientTests.base))
        #expect(client.writeLimit === AQWriteLimit.shared)
    }
}
