import HFRClient
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// A storage message the app cannot read switches the storage off with legacy's warning (`MPStorage.m:888-891`
/// @ 87fe0d1c, #1717), and nothing is written to the forum. The forum side is scripted.
extension MPStorageSyncModelTests {
    @Test func anUnreadableStorageMessageSwitchesTheStorageOffAndSaysSo() async throws {
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.remote.fail(with: .invalidDocument)
        await fixture.model.start()
        #expect(!fixture.model.isOn)
        #expect(!fixture.appSwitch.isOn, "kept for the next launch")
        #expect(fixture.model.warning == MPStorageSyncModel.unreadableWarning)
        #expect(
            MPStorageSyncModel.unreadableWarning == "Le MP de stockage semble être erroné. La fonctionnalité va être désactivée."
        )
        // Off: no later call contacts the forum.
        await fixture.model.resync()
        await fixture.model.start()
        #expect(await fixture.remote.calls == [.read(7)])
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
        #expect(!fixture.model.isOn && fixture.model.warning == MPStorageSyncModel.unreadableWarning)
        #expect(await fixture.copies.copy(for: Self.account)?.pending != nil, "the edit stays on the device")
    }

    /// Legacy reads the message when the switch is turned on, and turns it off again with the same alert.
    @Test func switchingOnOverAnUnreadableStorageLeavesItOffAndSaysSo() async throws {
        let fixture = try await Self.make(thread: 7, state: .declined)
        await fixture.remote.fail(with: .invalidDocument)
        await fixture.model.setEnabled(true)
        #expect(!fixture.model.isOn && !fixture.model.asksCreation)
        #expect(fixture.model.warning == MPStorageSyncModel.unreadableWarning && fixture.model.switchError == nil, "one alert")
        #expect(await fixture.remote.calls.contains(.save) == false)
        #expect(await fixture.remote.calls.contains(.create) == false)
    }

    @Test(arguments: [
        MPStorageTransportError.network(.offline), .searchLimitReached(pages: 50), .unexpectedPage, .notStorageForm,
        .notVerified(readBack: nil), .posting(.notLoggedIn)
    ])
    func anotherFailureLeavesTheStorageOn(_ failure: MPStorageTransportError) async throws {
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.remote.fail(with: failure)
        await fixture.model.resync()
        #expect(fixture.model.isOn && fixture.model.warning == nil)
    }

    @Test func aReadableMessageSwitchesOnAgain() async throws {
        let fixture = try await Self.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7))
        await fixture.remote.fail(with: .invalidDocument)
        await fixture.model.resync()
        fixture.model.warning = nil
        await fixture.remote.fail(with: nil)
        await fixture.model.setEnabled(true)
        #expect(fixture.model.isOn && fixture.model.warning == nil && fixture.model.status == .idle)
    }
}
