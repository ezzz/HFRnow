// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// Reads a response body from a byte stream with a size cap (#1506).
///
/// `URLSession.AsyncBytes` has no chunk API, but the cost of the old loop was `Data.append(_: UInt8)` per byte (measured about
/// 10 ns a byte in Release, against about 2 ns for the iterator itself): bytes are gathered in a 16 KiB array and flushed to the
/// `Data` in blocks. The cap stays exact: the stream is never pulled past `limit + 1` bytes, and the byte that would make the
/// body larger than `limit` fails the read without being stored.
enum CappedBodyReader {
    private static let chunkSize = 16_384

    /// The whole body, or `NetworkError.invalidResponse` as soon as it is known to be longer than `limit` bytes.
    static func read<Bytes: AsyncSequence>(_ bytes: Bytes, limit: Int, expected: Int = 0) async throws -> Data
    where Bytes.Element == UInt8 {
        var data = Data()
        data.reserveCapacity(min(max(0, expected), max(0, limit)))
        var chunk = [UInt8]()
        chunk.reserveCapacity(chunkSize)
        var total = 0
        for try await byte in bytes {
            guard total < limit else { throw NetworkError.invalidResponse }
            chunk.append(byte)
            total += 1
            if chunk.count == chunkSize {
                data.append(contentsOf: chunk)
                chunk.removeAll(keepingCapacity: true)
            }
        }
        data.append(contentsOf: chunk)
        return data
    }
}
