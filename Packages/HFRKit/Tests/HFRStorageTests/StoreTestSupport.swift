// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
@testable import HFRStorage

// What only the tests ask of the stores, and the doubles only they build: kept here so the module declares nothing the app does
// not call (#2082). Each reads through the store's own code.

/// The list of erased accounts in memory; it goes through the same envelope as the Keychain store.
final class InMemoryErasedAccountStore: ErasedAccountStore {
    private let envelope: Data?

    /// A store holding `envelope` (raw bytes, possibly invalid), or nothing.
    init(envelope: Data? = nil) {
        self.envelope = envelope
    }

    func keys() throws -> Set<String> {
        try envelope.map(ErasedAccountsEnvelope.decode) ?? []
    }
}

/// Fixed legacy accounts.
struct InMemoryLegacyAccountSource: LegacyAccountSource {
    private let result: Result<[LegacyAccountRecord], LegacyImportError>

    init(_ accounts: [LegacyAccountRecord] = []) {
        result = .success(accounts)
    }

    init(failing error: LegacyImportError) {
        result = .failure(error)
    }

    func accounts() throws(LegacyImportError) -> [LegacyAccountRecord] {
        try result.get()
    }
}

/// `LegacyDefaults` over fixed values.
struct InMemoryLegacyDefaults: LegacyDefaults {
    private let values: [String: LegacyValue]

    init(_ values: [String: LegacyValue] = [:]) {
        self.values = values
    }

    /// Defaults from a `defaults export` plist; empty when it is not a dictionary.
    init(plist data: Data) {
        if case .dictionary(let values) = LegacyValue.parse(data) {
            self.values = values
        } else {
            self.values = [:]
        }
    }

    func value(forKey key: String) -> LegacyValue? {
        values[key]
    }
}

typealias InMemoryPseudoListPersistence = InMemorySmallStorePersistence<PseudoListDocument>

extension CredentialStore {
    /// Stored accounts, main flag included.
    func accounts() throws -> [Account] {
        try load().accounts
    }

    /// The main account, if any.
    func mainAccount() throws -> Account? {
        try load().main
    }
}

extension CacheDirectory {
    /// Size in bytes of the files of an area; 0 for an unsafe one.
    func size(of area: CacheArea) -> Int {
        guard let folder = try? safeURL(for: area),
              let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else { return 0 }
        var total = 0
        for case let file as URL in walker {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false)),
                  attributes[.type] as? FileAttributeType == .typeRegular else { continue }
            total += (attributes[.size] as? NSNumber)?.intValue ?? 0
        }
        return total
    }
}

extension SettingsStore {
    /// Removes the stored value so the default applies again.
    func reset<Value>(_ setting: Setting<Value>) {
        removeValue(forKey: setting.key)
    }
}

extension DraftStore {
    /// Every live draft of an account, most recently saved first.
    func drafts(account: String) -> [Draft] {
        let key = AccountKey.make(account)
        return liveDrafts(now: clock()).filter { $0.account == key }.sorted { $0.updatedAt > $1.updatedAt }
    }
}

extension AppSmileyFavoritesStore {
    func contains(code: String, account: String) -> Bool {
        favorites(for: account).contains { $0.code == code }
    }
}

extension SuperFavoritesStore {
    func contains(_ topic: TopicID, account: String) -> Bool {
        favorites(for: account).contains { $0.topic == topic }
    }
}

extension FavoritesLayoutStore {
    func isCollapsed(_ section: String) -> Bool {
        collapsedSections().contains(section.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

extension PseudoListStore {
    /// Whether `pseudo` is on the account's blocklist, by the store's own matching rule.
    func isBlocked(_ pseudo: String, account: String) -> Bool {
        let target = PseudoNormalizer.comparisonForm(pseudo)
        return blocklist(for: account).contains { PseudoNormalizer.comparisonForm($0.pseudo) == target }
    }
}
