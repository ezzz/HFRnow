import Foundation
@testable import HFRClient
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// #2035: the storage thread disappeared (deleted from the MP list, say). A new or another thread takes what the device holds: nothing
/// is removed from the device because the new thread lacks it.
@MainActor
struct MPStorageNewThreadTests {
    private typealias Blocklist = BlocklistSyncModelTests

    /// `Alpha` and `Beta` on the device and in thread 7, synced; then thread 7 is gone.
    private static func withoutItsThread(then thread: Int? = nil, holding names: [String] = []) async throws -> Blocklist.Fixture {
        let fixture = try await Blocklist.make(
            thread: 7, state: .on, copy: MPStorageCopy(post: 7, base: blocklistDocumentText(["Alpha", "Beta"])),
            remote: ["Alpha", "Beta"], local: ["Alpha", "Beta"]
        )
        await fixture.base.model.start()
        await fixture.remote.replaceThread(with: thread, text: blocklistDocumentText(names))
        return fixture
    }

    /// The reviewer's case: a pseudo blocked once the thread is gone, then « OK » to the creation question.
    @Test func aThreadCreatedWithABlockWaitingKeepsTheWholeList() async throws {
        let fixture = try await Self.withoutItsThread()
        try await fixture.manager.add("Gamma", to: .blocklist)
        await fixture.sync.handle(BlocklistChange(pseudo: "Gamma", added: true))
        #expect(fixture.base.model.asksCreation)
        await fixture.base.model.answerCreation(true)
        #expect(Set(try await fixture.remote.blocklist()) == ["Alpha", "Beta", "Gamma"])
        #expect(Set(await fixture.local()) == ["Alpha", "Beta", "Gamma"])
        #expect(fixture.base.model.isOn && fixture.base.model.warning == nil && fixture.base.model.status == .idle)
    }

    /// The MP list shows another storage thread, with its own list: both are kept, on both sides.
    @Test(arguments: [true, false])
    func anotherThreadIsUnitedWithTheDevice(blocksFirst: Bool) async throws {
        let fixture = try await Self.withoutItsThread(then: 8, holding: ["Delta"])
        var expected: Set<String> = ["Alpha", "Beta", "Delta"]
        if blocksFirst {
            try await fixture.manager.add("Gamma", to: .blocklist)
            await fixture.sync.handle(BlocklistChange(pseudo: "Gamma", added: true))
            expected.insert("Gamma")
        } else {
            await fixture.base.model.resync()
        }
        #expect(Set(try await fixture.remote.blocklist()) == expected)
        #expect(Set(await fixture.local()) == expected)
    }

    /// Bookmarks and flags live in the document only: a created thread takes them too.
    @Test func aCreatedThreadTakesTheBookmarksAndTheFlags() async throws {
        let flag = MPStorageMPFlag(topic: 31, pValue: "1", href: "t555", page: 2)
        let bookmark = sampleBookmark(label: "Carafe")
        var document = try MPStorageCodec.decode(try bookmarkDocumentText([bookmark]))
        _ = try document.upsertMPFlag(flag, stamp: MPStorageStamp(date: MPStorageSyncModelTests.now))
        let text = try MPStorageCodec.encodeForWriting(document)
        let fixture = try await MPStorageSyncModelTests.make(thread: 7, state: .on, copy: MPStorageCopy(post: 7, base: text), text: text)
        await fixture.remote.mergeOnSave()
        await fixture.model.start()
        await fixture.remote.replaceThread(with: nil, text: FakeMPStorageRemote.emptyDocument)
        await fixture.model.resync()
        #expect(fixture.model.asksCreation)
        await fixture.model.answerCreation(true)
        let written = try MPStorageCodec.decode(await fixture.remote.text)
        #expect(BookmarkList.bookmarks(in: written).map(\.id) == [bookmark.id])
        #expect(MPStorageSync.flag(forThread: 31, in: written)?.page == 2)
        #expect(BookmarkList.bookmarks(in: fixture.model.document(for: .bookmarks)).map(\.id) == [bookmark.id])
    }

    /// The thread exists, only the write that follows failed: the storage stays on, the change waits, and nothing says « Failed to
    /// create MPStorage ».
    @Test(arguments: [MPStorageTransportError.network(.offline), .posting(.unconfirmed(.transport(.timedOut)))])
    func aWriteThatFailsAfterTheCreationLeavesTheStorageOn(_ failure: MPStorageTransportError) async throws {
        let fixture = try await Self.withoutItsThread()
        try await fixture.manager.add("Gamma", to: .blocklist)
        await fixture.sync.handle(BlocklistChange(pseudo: "Gamma", added: true))
        await fixture.remote.failSaves(with: failure)
        await fixture.base.model.answerCreation(true)
        let model = fixture.base.model
        #expect(model.isOn && fixture.base.appSwitch.isOn)
        #expect(model.warning == nil && model.switchError == nil && !model.asksCreation)
        #expect(model.status == .failed(MPStorageSyncModel.message(for: .transport(failure))), "said under the switch")
        #expect(Set(await fixture.local()) == ["Alpha", "Beta", "Gamma"])

        await fixture.remote.failSaves(with: nil)
        await model.resync()
        #expect(Set(try await fixture.remote.blocklist()) == ["Alpha", "Beta", "Gamma"])
        #expect(await fixture.remote.calls.filter { $0 == .create }.count == 1)
    }

    /// Each account has its own thread, copy and list: the other account's new thread takes nothing of this one's.
    @Test func anotherAccountsNewThreadTakesOnlyItsOwnList() async throws {
        let fixture = try await Self.withoutItsThread()
        let remote = FakeMPStorageRemote(thread: nil)
        await remote.mergeOnSave()
        let bob = MPStorageSyncModel(
            account: "Bob",
            sync: MPStorageSync(remote: remote, persistence: MPStorageCopyPersistence(store: fixture.base.copies, account: "Bob")),
            appSwitch: fixture.base.appSwitch, isLoggedIn: { true }, clock: { MPStorageSyncModelTests.now }
        )
        let changes = BlocklistChangeLog(held: HeldBlocklistChanges())
        let sync = BlocklistSyncModel(mpStorage: bob, store: fixture.store, changes: changes, refreshLists: {})
        try await fixture.store.block("Delta", account: "Bob")
        await bob.start()
        await bob.answerCreation(true)
        #expect(try await remote.blocklist() == ["Delta"])
        #expect(await fixture.store.blocklist(for: "Bob").map(\.pseudo) == ["Delta"])
        #expect(Set(await fixture.local()) == ["Alpha", "Beta"])
        withExtendedLifetime(sync) {}
    }
}

extension FakeMPStorageRemote {
    /// The storage thread is gone, or another one (`thread`) is in the MP list; `text` is what the next thread holds.
    func replaceThread(with thread: Int?, text: String) {
        self.thread = thread
        self.text = text
    }

    func failSaves(with failure: MPStorageTransportError?) { saveFailure = failure }
}
