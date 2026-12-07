import Foundation
import HFRModels

extension SyncedListsStore {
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
        let keys = Self.accountSlots.compactMap { Self.erasableKey($0, accountKey: accountKey) }
        for key in keys { synced[key] = nil }
        dropQuarantined(keys)
        // The Apple ID whose cloud holds the lists; none (never signed in, none now): this device uploaded nothing.
        let holder = owner ?? cloud.accountIdentity()
        if let holder { erasures[holder] = Array(Set(erasures[holder] ?? []).union([accountKey])).sorted() }
        saveDeviceState()
        settlePendingErasures()
        erasing += 1
        for slot in Self.accountSlots where await isReadable(slot) { _ = await empty(slot, name: accountKey) }
        erasing -= 1
        if eraseDeferred, erasing == 0 {
            eraseDeferred = false
            await reconcile()
        }
        return holder.map { !(erasures[$0] ?? []).contains(accountKey) } ?? false
    }

    /// Removes the cloud keys of the accounts erased for the Apple ID that is signed in and owns the lists; others wait.
    func settlePendingErasures() {
        guard let owner, let accounts = erasures[owner], !accounts.isEmpty, isActive else { return }
        for accountKey in accounts {
            for slot in Self.accountSlots {
                if let key = Self.erasableKey(slot, accountKey: accountKey) { cloud.removeValue(forKey: key) }
            }
        }
        erasures[owner] = nil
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
