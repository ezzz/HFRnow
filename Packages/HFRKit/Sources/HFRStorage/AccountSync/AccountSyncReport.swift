import Foundation

/// What one sync operation did to this device.
public struct AccountSyncReport: Sendable, Hashable {
    /// Pseudos added to this device or whose stored credentials were replaced by another device's.
    public var replaced: Set<String> = []
    /// Pseudos removed from this device.
    public var dropped: Set<String> = []
    /// Set when the device switched itself off.
    public var switchedOff: AccountSyncSwitchOff?
    /// True when the accounts were imported from the synchronizable copy (first launch on a new device).
    public var bootstrapped = false
    /// True when the synchronizable item was written.
    public var itemWritten = false

    /// An empty report.
    public init() {}
}

/// Why a sync operation could not run.
public enum AccountSyncError: Error, Sendable, Hashable {
    /// Another device kept changing the synchronizable item between this device's read and its write.
    case itemChanged
    /// This device's state item was written by a later version of the app (a `version` this one does not know). Nothing
    /// was read as off and nothing was written over it: the later version can still read the switch and the tombstones it
    /// honoured (#1200 P3). No operation resets it.
    case stateFromLaterVersion
    /// This device's state item holds bytes no version wrote as they are (not a state, or a state missing its fields).
    /// Nothing was written over them; only the user's explicit switch-off (`switchOff`) resets it to off (#1200 P3,
    /// operator option (b)).
    case damagedState
}
