// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// Everything the pseudo lists persist, in one file so a save is atomic across lists.
public struct PseudoListDocument: SmallStoreDocument {
    /// Format version written by this code. A larger version on disk is never overwritten (see `PseudoListStore`).
    public static let currentVersion = 1

    /// A document without any list.
    public static var empty: Self { Self() }
    /// The first release wrote this file pretty-printed with sorted keys; it re-saves identically.
    public static var fileFormat: SmallStoreFileFormat {
        SmallStoreFileFormat(
            encoder: {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                return encoder
            },
            decoder: { JSONDecoder() }
        )
    }

    /// Format version.
    public var version: Int
    /// Blocklists keyed by the account key (`AccountKey`, ADR 0013 §7).
    public var blocklists: [String: [PseudoListEntry]]
    /// The allowlist, shared by all accounts (legacy `whiteList.plist` is global).
    public var allowlist: [PseudoListEntry]

    /// Creates a document.
    public init(
        version: Int = PseudoListDocument.currentVersion,
        blocklists: [String: [PseudoListEntry]] = [:],
        allowlist: [PseudoListEntry] = []
    ) {
        self.version = version
        self.blocklists = blocklists
        self.allowlist = allowlist
    }
}
