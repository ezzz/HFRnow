import HFRClient
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// A storage message the app cannot read switches the account's storage off with legacy's warning (`MPStorage.m:888-891`
/// @ 87fe0d1c, #1717), and nothing is written to the forum. The forum side is scripted.
extension MPStorageSyncModelTests {
    @Test func anUnreadableStorageMessageSwitchesTheStorageOffAndSaysSo() async throws {
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.remote.fail(with: .invalidDocument)
        await fixture.model.start()
        #expect(fixture.model.record == MPStorageSyncRecord(state: .off, decidedAt: Self.now))
        #expect(fixture.states.record(for: Self.account)?.state == .off, "kept for the next launch")
        #expect(fixture.model.warnsUnreadableStorage)
        #expect(
            MPStorageSyncModel.unreadableWarning == "Le MP de stockage semble être erroné. La fonctionnalité va être désactivée."
        )
        // Off: no later call contacts the forum.
        await fixture.model.resync()
        await fixture.model.start()
        #expect(await fixture.remote.calls == [.read(7)])
        #expect(fixture.states.record(for: "Bob") == .unasked, "this account only")
    }

    /// A local edit made while the storage was on: the read before the write fails, so nothing is sent.
    @Test func anEditAgainstAnUnreadableStorageWritesNothingAndSwitchesOff() async throws {
        let fixture = try await Self.make(
            thread: 7, state: .on, copy: MPStorageCopy(post: 7, base: FakeMPStorageRemote.emptyDocument)
        )
        await fixture.remote.fail(with: .invalidDocument)
        await fixture.model.edit(.ignoreList) { document, stamp in
            try document.addBlocklistEntry(username: "user9", stamp: stamp)
        }
        #expect(await fixture.remote.calls == [.read(7)])
        #expect(fixture.model.record?.state == .off && fixture.model.warnsUnreadableStorage)
        #expect(await fixture.copies.copy(for: Self.account)?.pending != nil, "the edit stays on the device")
    }

    /// Legacy reads the message when the switch is turned on, and turns it off again with the same alert.
    @Test func switchingOnOverAnUnreadableStorageLeavesItOffAndSaysSo() async throws {
        let fixture = try await Self.make(thread: 7, state: .declined)
        await fixture.remote.fail(with: .invalidDocument)
        await fixture.model.setEnabled(true)
        #expect(fixture.model.record?.state == .off)
        #expect(fixture.model.warnsUnreadableStorage && !fixture.model.asksCreation)
        #expect(await fixture.remote.calls.contains(.save) == false)
        #expect(await fixture.remote.calls.contains(.create) == false)
    }

    /// The storage of an account that never chose is not on: the automatic search says nothing, as legacy, which read nothing then.
    @Test func anAccountThatNeverChoseIsNotWarned() async throws {
        let fixture = try await Self.make(thread: 7)
        await fixture.remote.fail(with: .invalidDocument)
        await fixture.model.start()
        #expect(fixture.model.record == .unasked)
        #expect(!fixture.model.warnsUnreadableStorage)
    }

    @Test(arguments: [
        MPStorageTransportError.network(.offline), .searchLimitReached(pages: 50), .unexpectedPage, .notStorageForm,
        .notVerified(readBack: nil), .posting(.notLoggedIn)
    ])
    func anotherFailureLeavesTheStorageOn(_ failure: MPStorageTransportError) async throws {
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.remote.fail(with: failure)
        await fixture.model.resync()
        #expect(fixture.model.isOn && !fixture.model.warnsUnreadableStorage)
    }

    @Test func aReadableMessageSwitchesOnAgain() async throws {
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.remote.fail(with: .invalidDocument)
        await fixture.model.resync()
        fixture.model.warnsUnreadableStorage = false
        await fixture.remote.fail(with: nil)
        await fixture.model.setEnabled(true)
        #expect(fixture.model.isOn && !fixture.model.warnsUnreadableStorage && fixture.model.status == .idle)
    }
}
