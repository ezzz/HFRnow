// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRStorage

/// A fresh, empty in-memory store and the raw envelope accessors used to plant or inspect stored bytes.
private func makeSubject() -> StoreUnderTest {
    let store = InMemoryCredentialStore()
    return StoreUnderTest(store: store, plant: { store.envelope = $0 }, raw: { store.envelope })
}

/// A store plus access to its raw bytes.
struct StoreUnderTest {
    let store: any CredentialStore
    let plant: (Data) throws -> Void
    let raw: () throws -> Data?
}

@Suite struct CredentialStoreTests {
    @Test func anEmptyStoreHasNoAccountAndWritesNothing() throws {
        let subject = makeSubject()
        let store = subject.store
        let raw = subject.raw
        #expect(try store.accounts().isEmpty)
        #expect(try store.mainAccount() == nil)
        #expect(try store.setMain(pseudo: "nobody") == false)
        #expect(try raw() == nil)
    }

    @Test func accountsSurviveAReloadWithEveryField() throws {
        let subject = makeSubject()
        let store = subject.store
        var account = makeAccount("alice", hash: "fake-hash")
        account.avatarData = Data([0xFF, 0xD8])
        account.displayName = "Alice"
        account.cookies[0].expiresDate = Date(timeIntervalSince1970: 1_900_000_000)
        try store.save(account)
        try store.save(makeAccount("bob"), makeMain: false)

        let reloaded = try store.load()
        #expect(reloaded.accounts.count == 2)
        #expect(reloaded.main == account.withMain(true))
    }

    @Test func dedupePromotionAndMainSelectionGoThroughTheStore() throws {
        let subject = makeSubject()
        let store = subject.store
        try store.save(makeAccount("alice"))
        try store.save(makeAccount("bob"))
        try store.save(makeAccount("ALICE", cookie: "fresh"), makeMain: false)
        #expect(try store.accounts().map(\.pseudo) == ["alice", "bob"])
        #expect(try store.mainAccount()?.pseudo == "bob")
        #expect(try store.setMain(pseudo: "alice"))
        #expect(try store.deleteAccount(pseudo: "alice")?.cookies.first?.value == "fresh")
        #expect(try store.mainAccount()?.pseudo == "bob")
    }

    @Test func theEnvelopeIsVersionedAndHoldsNoPasswordField() throws {
        let subject = makeSubject()
        let store = subject.store
        let raw = subject.raw
        try store.save(makeAccount("alice"))
        let data = try #require(try raw())
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["version"] as? Int == CredentialEnvelope.currentVersion)
        let text = try #require(String(bytes: data, encoding: .utf8))
        #expect(!text.lowercased().contains("password"))
    }

    @Test func aNewerEnvelopeIsNeitherReadNorOverwritten() throws {
        let subject = makeSubject()
        let store = subject.store
        let plant = subject.plant
        let raw = subject.raw
        let newer = Data(#"{"version":2,"accounts":[],"vault":"opaque"}"#.utf8)
        try plant(newer)
        #expect(throws: CredentialStoreError.unsupportedVersion(2)) { try store.load() }
        #expect(throws: CredentialStoreError.unsupportedVersion(2)) { try store.save(makeAccount("alice")) }
        #expect(try raw() == newer)
    }

    @Test(arguments: [
        "not json",
        #"{"accounts":[]}"#,
        #"{"version":0,"accounts":[]}"#,
        #"{"version":"1","accounts":[]}"#,
        #"{"version":1,"accounts":{}}"#,
        #"{"version":1,"accounts":[{"pseudo":1}]}"#
    ])
    func aCorruptedEnvelopeIsNeverReplacedByAnEmptyOne(content: String) throws {
        let subject = makeSubject()
        let store = subject.store
        let plant = subject.plant
        let raw = subject.raw
        try plant(Data(content.utf8))
        #expect(throws: CredentialStoreError.corrupted) { try store.load() }
        #expect(throws: CredentialStoreError.corrupted) { try store.deleteAccount(pseudo: "x") }
        #expect(try raw() == Data(content.utf8))
        // Only an explicit reset clears it.
        try store.removeAll()
        #expect(try store.accounts().isEmpty)
        try store.removeAll()
    }

    @Test func aFailingEditWritesNothing() throws {
        let subject = makeSubject()
        let store = subject.store
        let raw = subject.raw
        try store.save(makeAccount("alice"))
        let before = try raw()
        struct Abort: Error {}
        #expect(throws: Abort.self) {
            try store.update { book in
                book.remove(pseudo: "alice")
                throw Abort()
            }
        }
        #expect(try raw() == before)
    }

    @Test func concurrentEditsAreSerialized() async throws {
        let subject = makeSubject()
        let store = subject.store
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<40 {
                group.addTask { try store.save(makeAccount("user\(index)"), makeMain: false) }
            }
            try await group.waitForAll()
        }
        #expect(try store.accounts().count == 40)
        #expect(try store.load().accounts.filter(\.isMain).count == 1)
    }

    @Test func storeErrorsCarryNoSecret() throws {
        let store = InMemoryCredentialStore(envelope: Data(#"{"version":1,"accounts":[{"cookies":"SECRET-VALUE"}]}"#.utf8))
        let error = try #require(throws: CredentialStoreError.self) { try store.load() }
        #expect(!String(describing: error).contains("SECRET"))
        #expect(!String(reflecting: error).contains("SECRET"))
    }
}

extension Account {
    /// A copy with the main flag set, for comparisons.
    func withMain(_ isMain: Bool) -> Account {
        var copy = self
        copy.isMain = isMain
        return copy
    }
}
