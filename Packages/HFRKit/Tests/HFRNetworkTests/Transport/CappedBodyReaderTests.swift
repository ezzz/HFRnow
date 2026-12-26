// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Testing
@testable import HFRNetwork

private final class PullCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func increment() {
        lock.lock()
        value += 1
        lock.unlock()
    }

    var pulls: Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

/// A byte stream over `Data` that counts how many bytes the reader pulled from it.
private struct CountingBytes: AsyncSequence {
    typealias Element = UInt8
    let data: Data
    let pulled: PullCounter?

    struct AsyncIterator: AsyncIteratorProtocol {
        let data: Data
        let pulled: PullCounter?
        var index = 0

        mutating func next() async -> UInt8? {
            guard index < data.count else { return nil }
            defer { index += 1 }
            pulled?.increment()
            return data[data.startIndex + index]
        }
    }

    func makeAsyncIterator() -> AsyncIterator { AsyncIterator(data: data, pulled: pulled) }
}

/// `CappedBodyReader` reads a size-capped body without a per-byte `Data.append` (#1506) and keeps the cap exact.
struct CappedBodyReaderTests {
    private static func body(_ size: Int) -> Data { Data((0..<size).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ 7) }) }

    @Test func anEmptyBodyIsEmpty() async throws {
        let counter = PullCounter()
        let data = try await CappedBodyReader.read(CountingBytes(data: Data(), pulled: counter), limit: 10)
        #expect(data.isEmpty)
        #expect(counter.pulls == 0)
    }

    /// Sizes around the chunk size (16 KiB), so a partial last chunk and exact multiples are covered.
    @Test(arguments: [1, 255, 16_383, 16_384, 16_385, 40_000])
    func aBodyExactlyAtTheLimitIsReturnedIntact(size: Int) async throws {
        let expected = Self.body(size)
        let counter = PullCounter()
        let data = try await CappedBodyReader.read(CountingBytes(data: expected, pulled: counter), limit: size)
        #expect(data == expected)
        #expect(counter.pulls == size)
    }

    /// One byte over the limit is refused, after pulling exactly `limit + 1` bytes: never more.
    @Test(arguments: [0, 1, 16_383, 16_384, 16_385, 40_000])
    func oneByteOverTheLimitIsRefusedWithoutReadingFurther(limit: Int) async throws {
        let counter = PullCounter()
        let source = CountingBytes(data: Self.body(limit + 1_000), pulled: counter)
        await #expect(throws: NetworkError.invalidResponse) { try await CappedBodyReader.read(source, limit: limit) }
        #expect(counter.pulls == limit + 1)
    }

    @Test func aBodyUnderTheLimitIsReturnedIntact() async throws {
        let expected = Self.body(5_000)
        let data = try await CappedBodyReader.read(CountingBytes(data: expected, pulled: nil), limit: 20_000)
        #expect(data == expected)
    }
}
