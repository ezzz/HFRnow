// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

extension SyncedListsStore {
    /// Accounts erased here whose cloud keys wait for their Apple ID (by its identity: `SyncedListsDeviceState.erasures`),
    /// and the erases running now.
    struct EraseState {
        var pending: [String: [String]] = [:]
        /// How many erases run; the events that come meanwhile are replaced by one reconcile when they end.
        var running = 0
        var deferred = false
        /// Counts the erases started, so a push that read its list before one does not write it after.
        var generation = 0
    }

    /// An event of `run()`: handled, unless an account erase is half way (its local lists are not emptied yet, and a push now
    /// would give them back to the cloud); one reconcile follows the erase instead.
    func handleUnlessErasing(_ event: Event) async {
        guard erase.running == 0 else {
            erase.deferred = true
            return
        }
        await handle(event)
    }

    /// The stores kept per account, in the cloud and on the device.
    private static let accountSlots: [Slot] = [.superFavorites, .smileyFavorites, .positions]

    /// Erases one account's lists everywhere this device reaches (#1595): its three cloud keys in the iCloud store of the
    /// current Apple ID, the digests of those lists and any copy of them set aside for that Apple ID, then its local
    /// super-favourites, smiley favourites and reading positions, so nothing comes back from this device's own cloud copy.
    /// The account need not be in `accounts()` any more (a removed account keeps its cloud keys otherwise); the other
    /// accounts' keys, the allowlist, the upload history and the lists set aside for another Apple ID are not touched.
    ///
    /// The cloud keys go before the local lists, and the sync handles no event in between, so a push never puts the lists
    /// back. With no Apple ID signed in, or while the sync is paused, the removal is recorded in the device file and runs
    /// when the Apple ID is back (`SyncedListsDeviceState.erasures`): until then the cloud still holds the lists, and they are
    /// not applied over the emptied local ones. Other devices keep their local copies until they sync (and may push them
    /// again: an erase is not a synced deletion). Returns whether the cloud keys are gone now.
    @discardableResult
    public func eraseAccount(_ account: String) async -> Bool {
        let accountKey = AccountKey.make(account)
        guard deviceStateLoaded, !accountKey.isEmpty else { return false }
        erase.generation += 1
        let keys = Self.accountSlots.compactMap { Self.erasableKey($0, accountKey: accountKey) }
        for key in keys { synced[key] = nil }
        dropQuarantined(keys)
        // The Apple ID whose cloud holds the lists; none (never signed in, none now): this device uploaded nothing.
        let holder = owner ?? cloud.accountIdentity()
        if let holder { erase.pending[holder] = Array(Set(erase.pending[holder] ?? []).union([accountKey])).sorted() }
        saveDeviceState()
        settlePendingErasures()
        erase.running += 1
        for slot in Self.accountSlots where await isReadable(slot) { _ = await empty(slot, name: accountKey) }
        erase.running -= 1
        if erase.deferred, erase.running == 0 {
            erase.deferred = false
            await reconcile()
        }
        return holder.map { !(erase.pending[$0] ?? []).contains(accountKey) } ?? false
    }

    /// The entry of `erasures` that stands for the upload history (#1754): upper case, so never an `AccountKey`, which is
    /// lower-cased. A build before #1754 reads it as an account and removes keys that do not exist.
    static let rehostHistoryErasure = "#REHOST-HISTORY"

    /// Erases the upload history (#1754, ADR 0013 Amendment 8) as an account is erased (Amendment 7): the `rehosthistory` key
    /// is removed from the iCloud store of the Apple ID that holds it (removed, never written empty: another device would
    /// apply an empty history), then the device's history is emptied, uploads and removals; the sync handles no event in
    /// between, so a push cannot put it back. With no Apple ID signed in, or while the sync is paused, the removal is recorded
    /// in the device file (`SyncedListsDeviceState.erasures`) and runs when that Apple ID is back, before anything of its
    /// cloud is applied. A history set aside for another Apple ID (Amendment 4) stays in the device file. Other devices keep
    /// their local history and may push it again. Returns whether the cloud key is gone now.
    @discardableResult
    public func eraseRehostHistory() async -> Bool {
        guard deviceStateLoaded else { return false }
        erase.generation += 1
        let marker = Self.rehostHistoryErasure
        dropQuarantined([Self.rehostHistoryKey])
        let holder = owner ?? cloud.accountIdentity()
        if let holder { erase.pending[holder] = Array(Set(erase.pending[holder] ?? []).union([marker])).sorted() }
        saveDeviceState()
        settlePendingErasures()
        erase.running += 1
        if let rehostHistory { _ = try? await rehostHistory.replace(with: .empty) }
        erase.running -= 1
        if erase.deferred, erase.running == 0 {
            erase.deferred = false
            await reconcile()
        }
        return holder.map { !(erase.pending[$0] ?? []).contains(marker) } ?? false
    }

    /// Removes the cloud keys of the accounts erased for the Apple ID that is signed in and owns the lists; others wait.
    func settlePendingErasures() {
        guard let owner, let accounts = erase.pending[owner], !accounts.isEmpty, isActive else { return }
        for accountKey in accounts {
            if accountKey == Self.rehostHistoryErasure {
                cloud.removeValue(forKey: Self.rehostHistoryKey)
                continue
            }
            for slot in Self.accountSlots {
                if let key = Self.erasableKey(slot, accountKey: accountKey) { cloud.removeValue(forKey: key) }
            }
        }
        erase.pending[owner] = nil
        saveDeviceState()
    }

    /// The cloud key of one of an account's lists, nil when it is too long for the store (it was never written).
    private static func erasableKey(_ slot: Slot, accountKey: String) -> String? {
        let key = "\(slot.rawValue).\(accountKey)"
        return key.utf8.count <= maximumKeyLength ? key : nil
    }

    /// Drops the lists under `keys`, and their digests, from what is set aside for the Apple ID signed in.
    private func dropQuarantined(_ keys: [String]) {
        let names = Set(keys + keys.map { Self.digestPrefix + $0 })
        for holder in Array(unsaved.keys) where cloud.isCurrentAccount(holder) {
            unsaved[holder]?.values = unsaved[holder]?.values.filter { !names.contains($0.key) } ?? [:]
            if unsaved[holder]?.values.isEmpty == true { unsaved[holder] = nil }
        }
        _ = try? device.mutate { document throws(SmallStoreError) in
            var changed = false
            for (holder, entry) in document.quarantine where cloud.isCurrentAccount(holder) {
                let kept = entry.values.filter { !names.contains($0.key) }
                guard kept.count != entry.values.count else { continue }
                document.quarantine[holder] = kept.isEmpty ? nil : SyncQuarantineEntry(savedAt: entry.savedAt, values: kept)
                changed = true
            }
            return changed
        }
    }
}
