// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

/// The per-account blocklist and the global allowlist.
///
/// Legacy `BlackList.m` could overwrite the stored lists with an empty dictionary: `-init` skipped `load` when no
/// account was current, and the next `save` wrote the empty in-memory state (audit E §7.2). Here the first access
/// loads the document and, if that fails (corrupt, unreadable, newer format), every read answers "empty" but every
/// write throws and nothing is saved, until `reload()` succeeds or `discardUnreadableData()` is called explicitly.
///
/// Server synchronisation (MPStorage) is not here.
public actor PseudoListStore {
    private var state: SmallStoreState<PseudoListDocument>

    /// Creates a store over `persistence`; nothing is read until the first call.
    public init(persistence: any SmallStorePersistence<PseudoListDocument>) {
        state = SmallStoreState(persistence: persistence)
    }

    // MARK: Reading

    /// The blocklist of an account, in the order entries were added. Empty while the stored data is unreadable.
    public func blocklist(for account: String) -> [PseudoListEntry] {
        state.document()?.blocklists[AccountKey.make(account)] ?? []
    }

    /// The global allowlist, in the order entries were added.
    public func allowlist() -> [PseudoListEntry] {
        state.document()?.allowlist ?? []
    }

    /// Whether `pseudo` is on the account's blocklist.
    public func isBlocked(_ pseudo: String, account: String) -> Bool {
        Self.index(of: pseudo, in: blocklist(for: account)) != nil
    }

    /// Whether `pseudo` is allowed. A blocked pseudo is never allowed, as in legacy `isWL:` (`BlackList.m:119-121`).
    public func isAllowed(_ pseudo: String, account: String) -> Bool {
        !isBlocked(pseudo, account: account) && Self.index(of: pseudo, in: allowlist()) != nil
    }

    /// The reason writes are refused, or nil when the store is usable (loading it if needed).
    public func loadFailure() -> SmallStoreError? {
        state.failure()
    }

    // MARK: Writing

    /// Adds a pseudo to the account's blocklist. Returns false when it was already there (the list is then untouched).
    @discardableResult
    public func block(_ pseudo: String, account: String) throws(SmallStoreError) -> Bool {
        let key = try AccountKey.forWriting(account)
        return try state.mutate { (document) throws(SmallStoreError) in
            try Self.insert(pseudo, into: &document.blocklists[key, default: []])
        }
    }

    /// Removes a pseudo from the account's blocklist. Returns false when it was not there.
    @discardableResult
    public func unblock(_ pseudo: String, account: String) throws(SmallStoreError) -> Bool {
        try state.mutate { document in
            let key = AccountKey.make(account)
            guard var list = document.blocklists[key] else { return false }
            let removed = Self.remove(pseudo, from: &list)
            document.blocklists[key] = list.isEmpty ? nil : list
            return removed
        }
    }

    /// Adds a pseudo to the allowlist. Returns false when it was already there.
    @discardableResult
    public func allow(_ pseudo: String) throws(SmallStoreError) -> Bool {
        try state.mutate { (document) throws(SmallStoreError) in try Self.insert(pseudo, into: &document.allowlist) }
    }

    /// Removes a pseudo from the allowlist. Returns false when it was not there.
    @discardableResult
    public func disallow(_ pseudo: String) throws(SmallStoreError) -> Bool {
        try state.mutate { document in Self.remove(pseudo, from: &document.allowlist) }
    }

    // MARK: Recovery

    /// Reads the stored data again, for example after the user restored a file. Returns the failure if any.
    @discardableResult
    public func reload() -> SmallStoreError? {
        state.reload()
    }

    /// Sets the unreadable data aside (a `.corrupt` copy for files, never a deletion) and starts from empty lists.
    /// Only call it after the user agreed: this is the single way out of a failed load.
    public func discardUnreadableData() throws(SmallStoreError) {
        try state.discardUnreadableData()
    }

    // MARK: Internals

    private static func index(of pseudo: String, in list: [PseudoListEntry]) -> Int? {
        let target = PseudoNormalizer.comparisonForm(pseudo)
        return list.firstIndex { PseudoNormalizer.comparisonForm($0.pseudo) == target }
    }

    private static func insert(_ pseudo: String, into list: inout [PseudoListEntry]) throws(SmallStoreError) -> Bool {
        guard !PseudoNormalizer.comparisonForm(pseudo).isEmpty else { throw .invalidValue(reason: "empty pseudo") }
        guard index(of: pseudo, in: list) == nil else { return false }
        // Cleaned, case kept: an invisible character or a stray space would follow the entry into MPStorage, where
        // legacy clients (`BlackList.m:130-143`) remove U+200B only.
        list.append(PseudoListEntry(pseudo: PseudoNormalizer.cleaned(pseudo)))
        return true
    }

    /// Removes every matching entry: a list stored before LOT-072 can hold two spellings the rule now merges.
    private static func remove(_ pseudo: String, from list: inout [PseudoListEntry]) -> Bool {
        let target = PseudoNormalizer.comparisonForm(pseudo)
        let before = list.count
        list.removeAll { PseudoNormalizer.comparisonForm($0.pseudo) == target }
        return list.count != before
    }
}
