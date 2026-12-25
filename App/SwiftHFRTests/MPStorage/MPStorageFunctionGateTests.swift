import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// Legacy's single MP storage switch governs every function (`MPListView.swift:354-373`, `MessagesView.swift:3582-3606`
/// @ 87fe0d1c, #1727): the flags, the blacklist and the bookmarks work together while it is on.
@MainActor
struct MPStorageFunctionGateTests {
    private typealias Base = MPStorageSyncModelTests

    @Test func withTheStorageOnEveryFunctionWorks() async throws {
        let text = try Base.flagged([MPStorageMPFlag(topic: 31, pValue: "1", href: "t555", page: 2)])
        let fixture = try await Base.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7, base: text), text: text)
        await fixture.model.start()
        #expect(fixture.model.flag(for: messageThread(31, group: true))?.href == "t555")
        #expect(fixture.model.document(for: .ignoreList) != nil && fixture.model.document(for: .bookmarks) != nil)
        let changed = await fixture.model.edit(.ignoreList) { document, stamp in
            try document.addBlocklistEntry(username: "user9", stamp: stamp)
        }
        #expect(changed)
    }

    /// #859's list in an old record disables nothing: only its state is read, once.
    @Test(arguments: [MPStorageFunction.ignoreList, .mpFlags])
    func aRetiredPerAccountEntryDisablesNothing(function: MPStorageFunction) {
        let settings = InMemorySettingsStore([
            "mpstorage.alice": .string(#"{"decidedAt":"2027-01-15T08:00:00Z","disabled":["\#(function.rawValue)"],"state":"on"}"#)
        ])
        let appSwitch = MPStorageSwitch(settings: settings)
        appSwitch.adoptState(of: "Alice")
        #expect(appSwitch.isOn)
    }
}
