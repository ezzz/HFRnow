import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Synchronization
import Testing

/// A persistence that reads fine and refuses every write once `refuseWrites()` was called.
private final class FailingSavePersistence: SmallStorePersistence {
    private let inner = InMemoryPseudoListPersistence()
    private let refusing = Mutex(false)
    func refuseWrites() { refusing.withLock { $0 = true } }
    func load() throws -> PseudoListDocument? { try inner.load() }
    func save(_ document: PseudoListDocument) throws {
        if refusing.withLock({ $0 }) { throw CocoaError(.fileWriteUnknown) }
        try inner.save(document)
    }
    func quarantineUnreadableData() throws { try inner.quarantineUnreadableData() }
}

/// A persistence whose file cannot be read nor set aside.
private final class UnrecoverablePersistence: SmallStorePersistence {
    func load() throws -> PseudoListDocument? { throw CocoaError(.fileReadCorruptFile) }
    func save(_ document: PseudoListDocument) throws {}
    func quarantineUnreadableData() throws { throw CocoaError(.fileWriteNoPermission) }
}

/// What the pseudo editors' « Erreur » alert says (legacy's title, #2033).
@MainActor @Suite(.timeLimit(.minutes(5)))
struct PseudoListEditorErrorTests {
    @Test func aRefusedAddAfterADuplicateSaysTheAddFailed() async throws {
        let persistence = FailingSavePersistence()
        let store = PseudoListStore(persistence: persistence)
        try await store.block("Troll", account: "moi")
        let model = PseudoListEditorModel(kind: .blocklist, manager: PseudoListManager(store: store, account: "moi"))
        await model.load()
        model.draft = "troll"
        await model.add()
        #expect(model.errorMessage == "troll est déjà dans la liste.")
        persistence.refuseWrites()
        model.draft = "Autre"
        await model.add()
        #expect(model.errorMessage == PseudoListKind.blocklist.addFailure)
    }

    @Test func aRefusedRemovalNamesThePseudo() async throws {
        let persistence = FailingSavePersistence()
        let store = PseudoListStore(persistence: persistence)
        try await store.block("Troll", account: "moi")
        let model = PseudoListEditorModel(kind: .blocklist, manager: PseudoListManager(store: store, account: "moi"))
        await model.load()
        model.draft = "Ami" // sorts first: the swiped row
        await model.add()
        persistence.refuseWrites()
        await model.remove(at: IndexSet(integer: 0)).value
        #expect(model.errorMessage == PseudoListKind.blocklist.removeFailure("Ami"))
    }

    @Test func aRefusedResetSaysSo() async {
        let store = PseudoListStore(persistence: UnrecoverablePersistence())
        let model = PseudoListEditorModel(kind: .blocklist, manager: PseudoListManager(store: store, account: "moi"))
        await model.discardUnreadable()
        #expect(model.errorMessage == UnreadableDataRecovery.failure)
    }
}
