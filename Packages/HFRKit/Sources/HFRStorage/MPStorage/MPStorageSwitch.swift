// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// The one MP storage switch of the app, legacy's `mpstorage_active` (`AppSettingsView.swift:112` @ 87fe0d1c, #2035): off by default, the
/// same for every account. Only the member and a storage that cannot work change it; finding a storage thread does not.
///
/// Earlier builds kept one state per account (`MPStorageSyncStateStore`). `adoptState(of:)` reads the current account's once, for the
/// switch's first value; those records are then ignored, never deleted.
public struct MPStorageSwitch: Sendable {
    /// Set once the switch has its first value: from then on no account's record is read.
    static let adoptedKey = "mpstorage_active.adopted"

    private let settings: any SettingsStore

    /// The switch in `settings`, the app's settings store.
    public init(settings: any SettingsStore) {
        self.settings = settings
    }

    /// Whether the storage is on.
    public var isOn: Bool { settings.value(for: SettingKey.mpStorageActive) }

    /// Turns the storage on or off.
    public func set(_ isOn: Bool) {
        settings.set(isOn, for: SettingKey.mpStorageActive)
        settings.setRawValue(.bool(true), forKey: Self.adoptedKey)
    }

    /// The first value, once per device: what `account`, the current one, had chosen in an earlier build. Without a choice of its own
    /// the stored `mpstorage_active` stands (legacy's, or off); a record this build cannot read counts as off.
    public func adoptState(of account: String) {
        guard settings.rawValue(forKey: Self.adoptedKey) == nil else { return }
        switch MPStorageSyncStateStore(settings: settings).record(for: account)?.state {
        case .on?: set(true)
        case .declined?, .off?, nil: set(false)
        case .unasked?: set(isOn)
        }
    }
}
