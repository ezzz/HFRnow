import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// Legacy's single MP storage switch governs every function (`MPListView.swift:354-373`, `MessagesView.swift:3582-3606`
/// @ 87fe0d1c, #1727): the flags, the blacklist and the bookmarks work together while it is on, and #859's per-function list is
/// no longer read.
@MainActor
struct MPStorageFunctionGateTests {
    private typealias Base = MPStorageSyncModelTests

    @Test func withTheStorageOnEveryFunctionWorks() async throws {
        let text = try Base.flagged([MPStorageMPFlag(topic: 31, pValue: "1", href: "t555", page: 2)])
        let fixture = try await Base.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7, base: text), text: text)
        await fixture.model.start()
        #expect(fixture.model.isEnabled(.mpFlags))
        #expect(fixture.model.isEnabled(.ignoreList) && fixture.model.isEnabled(.bookmarks))
        #expect(fixture.model.flag(for: messageThread(31, group: true))?.href == "t555")
        #expect(fixture.model.document(for: .ignoreList) != nil)
        #expect(fixture.model.writeConsent(for: .ignoreList) == .sync)
        let changed = await fixture.model.edit(.ignoreList) { document, stamp in
            try document.addBlocklistEntry(username: "user9", stamp: stamp)
        }
        #expect(changed)
    }

    /// Without the account's record nothing is on.
    @Test func anUnreadableRecordTurnsEveryFunctionOff() async throws {
        let fixture = try await Base.make(thread: 7)
        fixture.settings.setRawValue(.string("paused"), forKey: "mpstorage.alice") // written by a newer build
        fixture.model.reloadRecord()
        #expect(fixture.model.record == nil)
        for function in MPStorageFunction.allCases { #expect(!fixture.model.isEnabled(function)) }
    }

    /// #859's list is no longer read: a stored entry (only ever written by tests of that option) disables nothing.
    @Test(arguments: [MPStorageFunction.ignoreList, .mpFlags])
    func aRetiredPerAccountEntryDisablesNothing(function: MPStorageFunction) async throws {
        let fixture = try await Base.make(thread: 7, state: .on)
        fixture.settings.setRawValue(
            .string(#"{"decidedAt":"2027-01-15T08:00:00Z","disabled":["\#(function.rawValue)"],"state":"on"}"#),
            forKey: "mpstorage.alice")
        fixture.model.reloadRecord()
        #expect(fixture.model.isEnabled(function))
        #expect(fixture.model.writeConsent(for: .ignoreList) == .sync)
    }

    @Test func theRefusalMessageNamesWhatIsLostAndThatNothingIsDeleted() {
        let message = MPStorageFunctionInfo.refusalMessage
        for function in MPStorageFunction.allCases { #expect(message.contains(MPStorageFunctionInfo.title(function))) }
        #expect(message.contains("Liste noire partagée") && message.contains("Favoris de messages"))
        // What is lost is the position kept in the storage message (#1727): the flags follow the storage.
        #expect(message.contains("Position des MP multiples (⚑)") && !message.contains("dark topic"))
        #expect(message.contains("Rien n'est supprimé"))
    }
}
