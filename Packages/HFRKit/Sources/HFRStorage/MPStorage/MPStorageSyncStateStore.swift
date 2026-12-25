// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// Reads the per-account MPStorage records earlier builds stored (ADR 0013 §7), for the one switch's first value
/// (`MPStorageSwitch.adoptState(of:)`). No build writes them any more, and none deletes them (#2035).
///
/// The value is a JSON string `{"decidedAt":"<ISO 8601>","state":"<state>"}`, plus a `"disabled"` list when a build of #859 stored
/// one (never read). A value this build cannot read (another shape, a state added by a newer build) is **unreadable**:
/// `record(for:)` answers nil.
public struct MPStorageSyncStateStore: Sendable {
    /// The prefix of every record key.
    public static let keyPrefix = "mpstorage."

    private let settings: any SettingsStore

    /// Creates the store over `settings`.
    public init(settings: any SettingsStore) {
        self.settings = settings
    }

    /// The record key of `account` (`md_user` as the app stores it): `mpstorage.<account key>`, nil for an empty key.
    public static func key(for account: String) -> String? {
        let accountKey = AccountKey.make(account)
        return accountKey.isEmpty ? nil : keyPrefix + accountKey
    }

    /// The account's record: `.unasked` when none is stored, nil when the stored value is unreadable.
    public func record(for account: String) -> MPStorageSyncRecord? {
        guard let key = Self.key(for: account) else { return .unasked }
        guard let raw = settings.rawValue(forKey: key) else { return .unasked }
        guard case .string(let text) = raw else { return nil }
        return try? Self.decoder.decode(MPStorageSyncRecord.self, from: Data(text.utf8))
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
