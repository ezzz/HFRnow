import Foundation

/// The notification ledger of each HFR account, on this device only (LOT-091, ADR 0013: notifications are per device).
///
/// A background check claims its turn with `markCheckedIfDue`, then takes what to notify with `recordNews`, which
/// records it in the same step: two checks that overlap (the App Intent and a Home refresh, or two intent runs) never
/// both get the same news. The app records what it showed too (`record`), so a count seen in the app is not notified
/// later (legacy reset `nb_mp` from the tab badge, `HFRplusAppDelegate.m:706`). Ledgers are keyed by account
/// key (ADR 0013 §7), so `Alice` and `alice` share one; removing an account drops its ledger.
public actor NotificationLedgerStore {
    private var state: SmallStoreState<NotificationLedgerDocument>

    /// Creates a store over `persistence`; nothing is read until the first call.
    public init(persistence: any SmallStorePersistence<NotificationLedgerDocument>) {
        state = SmallStoreState(persistence: persistence)
    }

    // MARK: Reading

    /// The account's ledger; an empty one when none is stored or the stored data is unreadable.
    public func ledger(for account: String) -> NotificationLedger {
        state.document()?.accounts[AccountKey.make(account)] ?? NotificationLedger()
    }

    /// The account keys that have a ledger (ADR 0013 §7), sorted; empty while the stored data is unreadable.
    public func accountKeys() -> [String] {
        (state.document()?.accounts.keys).map { $0.sorted() } ?? []
    }

    /// The reason writes are refused, or nil when the store is usable (loading it if needed).
    public func loadFailure() -> SmallStoreError? {
        state.failure()
    }

    // MARK: Writing

    /// Returns what `summary` holds that the account was not notified of, and records it, in one step: a second call
    /// with the same summary, even from an overlapping check, returns no news.
    public func recordNews(_ summary: NotificationSummary, account: String) throws(SmallStoreError) -> NotificationNews {
        if let reason = summary.invalidReason { throw .invalidValue(reason: reason) }
        var news = NotificationNews()
        _ = try update(account) { ledger in
            news = ledger.diff(summary: summary)
            return ledger.record(summary)
        }
        return news
    }

    /// Records a check at `now` when one is due (`NotificationLedger.isDue`), in one step: of two overlapping callers,
    /// one gets true. Returns false, and records nothing, when the last check is too recent.
    public func markCheckedIfDue(
        account: String, now: Date = .now, minimumInterval: TimeInterval
    ) throws(SmallStoreError) -> Bool {
        var due = false
        _ = try update(account) { ledger in
            due = ledger.isDue(now: now, minimumInterval: minimumInterval)
            return due && ledger.markChecked(at: now)
        }
        return due
    }

    /// Records `summary` as notified for the account (`NotificationLedger.record`), for what the app showed itself.
    /// Returns false when nothing changed.
    @discardableResult
    public func record(_ summary: NotificationSummary, account: String) throws(SmallStoreError) -> Bool {
        if let reason = summary.invalidReason { throw .invalidValue(reason: reason) }
        return try update(account) { ledger in ledger.record(summary) }
    }

    /// Applies one conversation read here (`mark` nil) or marked unread here to the account's recorded set, in one step
    /// (`NotificationLedger.setThread`, #1006): the rest of the set stays as the background check left it. Returns false when
    /// nothing changed.
    @discardableResult
    public func setThread(_ topic: Int, unread mark: UnreadThreadMark?, account: String) throws(SmallStoreError) -> Bool {
        if topic <= 0 { throw .invalidValue(reason: "thread number \(topic)") }
        if let mark, mark.topic != topic || mark.repliesCount < 0 { throw .invalidValue(reason: "thread mark \(mark.topic)") }
        return try update(account) { ledger in ledger.setThread(topic, unread: mark) }
    }

    /// Records a check of the account at `date` (`NotificationLedger.markChecked`). Returns false when nothing changed.
    @discardableResult
    public func markChecked(account: String, at date: Date = .now) throws(SmallStoreError) -> Bool {
        try update(account) { ledger in ledger.markChecked(at: date) }
    }

    /// Drops the account's ledger, when the account is removed from the app. Returns false when it had none.
    @discardableResult
    public func removeAccount(_ account: String) throws(SmallStoreError) -> Bool {
        let key = try AccountKey.forWriting(account)
        return try state.mutate { document in document.accounts.removeValue(forKey: key) != nil }
    }

    // MARK: Recovery

    /// Reads the stored data again, for example after the user restored a file. Returns the failure if any.
    @discardableResult
    public func reload() -> SmallStoreError? {
        state.reload()
    }

    /// Sets the unreadable data aside (a `.corrupt` copy for files, never a deletion) and starts from empty ledgers.
    /// Only call it after the user agreed: this is the single way out of a failed load.
    public func discardUnreadableData() throws(SmallStoreError) {
        try state.discardUnreadableData()
    }

    // MARK: Internals

    private func update(_ account: String, _ change: (inout NotificationLedger) -> Bool) throws(SmallStoreError) -> Bool {
        let key = try AccountKey.forWriting(account)
        return try state.mutate { document in
            var ledger = document.accounts[key] ?? NotificationLedger()
            guard change(&ledger) else { return false }
            document.accounts[key] = ledger
            return true
        }
    }
}
