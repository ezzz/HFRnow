// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// Whether MPStorage sync runs for one HFR account (ADR 0013 §7): replaces the legacy app-wide `mpstorage_active`.
public enum MPStorageSyncState: String, Sendable, Hashable, Codable, CaseIterable {
    /// No choice yet (the default): the app looks for a storage thread, and asks at the first write when there is none.
    case unasked
    /// Sync runs: found a thread, or the member switched it on. Named as ADR 0013 §7 and stored as is in iCloud.
    case on // swiftlint:disable:this identifier_name - the ADR's name; a raw-value alias would read worse at every call site
    /// The member answered no to the creation question; Réglages can switch it on later.
    case declined
    /// The member switched it off in Réglages.
    case off
}

/// What MPStorage does for an account: the shared ignore list, the bookmarks and the group MP flags, all governed by one switch,
/// as legacy's `mpstorage_active`.
public enum MPStorageFunction: String, Sendable, Hashable, CaseIterable {
    /// The shared list of ignored pseudos (LOT-131). The raw value is the MPStorage section's wire name: it stays `blacklist`.
    case ignoreList = "blacklist"
    /// Bookmarks of messages (LOT-132).
    case bookmarks
    /// The read position of group MPs, legacy's `mpFlags` (`Classes/MPStorage.m:466` @ 87fe0d1c, #858).
    case mpFlags
}

/// The per-account record `mpstorage.<account key>` = `{state, decidedAt}` (ADR 0013 §7), plus `disabled` (#859), the names of
/// the functions an earlier build let a member switch off. No build reads it any more (legacy's single switch governs every
/// function, #1727): it is decoded and written back unchanged, so a state change never erases what an earlier build stored.
public struct MPStorageSyncRecord: Sendable, Hashable, Codable {
    /// The account's state.
    public var state: MPStorageSyncState
    /// When the state was decided; nil for the default `unasked`.
    public var decidedAt: Date?
    /// Raw names of the functions an earlier build switched off, kept as stored.
    public var disabled: [String]?

    /// Creates a record.
    public init(state: MPStorageSyncState, decidedAt: Date? = nil, disabled: [String]? = nil) {
        self.state = state
        self.decidedAt = decidedAt
        self.disabled = disabled?.isEmpty == true ? nil : disabled
    }

    /// The record of an account nobody decided for yet.
    public static let unasked = MPStorageSyncRecord(state: .unasked)
}
