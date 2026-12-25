// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// A versioned JSON document persisted by one of the small stores (LOT-064).
public protocol SmallStoreDocument: Sendable, Hashable, Codable {
    /// Format version written by this code. A larger version on disk is never overwritten.
    static var currentVersion: Int { get }
    /// The document a store starts from when nothing is stored yet.
    static var empty: Self { get }
    /// How the document is written to and read from a file; the default suits a document without a special form.
    static var fileFormat: SmallStoreFileFormat { get }
    /// Format version of this document.
    var version: Int { get }
}

extension SmallStoreDocument {
    /// The default file form: sorted keys, `JSONEncoder`'s default dates.
    public static var fileFormat: SmallStoreFileFormat { .standard }
}

/// The encoder and decoder of a small store's file (#1539): a released build wrote each file in its own form (key
/// layout, date strategy), and what is already on disk must read back and re-save byte for byte, so each document
/// names its form here instead of the file persistence being copied per store.
public struct SmallStoreFileFormat: Sendable {
    let makeEncoder: @Sendable () -> JSONEncoder
    let makeDecoder: @Sendable () -> JSONDecoder

    /// A form from the two factories; a new coder is made for each use.
    public init(encoder: @escaping @Sendable () -> JSONEncoder, decoder: @escaping @Sendable () -> JSONDecoder) {
        makeEncoder = encoder
        makeDecoder = decoder
    }

    /// Sorted keys; dates in `JSONEncoder`'s default form (seconds since 2001, a plain JSON number on Darwin and Linux),
    /// which reads back the exact same `Date`: seconds since 1970 shifts the low bits.
    public static let standard = SmallStoreFileFormat(
        encoder: {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            return encoder
        },
        decoder: { JSONDecoder() }
    )
}
