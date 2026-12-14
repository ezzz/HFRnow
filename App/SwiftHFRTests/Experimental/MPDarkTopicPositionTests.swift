import Foundation
import HFRClient
import HFRModels
import HFRParsing
import HFRStorage
@testable import SwiftHFR
import Testing

/// « MP multiples → dark topic » reads a group conversation like a public topic (#858): the position the reader reaches (the
/// app's own, and legacy's MPStorage flag when the storage is on), the `⚑ page / max` label, the opening there, and the row
/// kept unread until the last page. Nothing leaves the process: the forum side is `FakeMPStorageRemote`.
@MainActor
struct MPDarkTopicPositionTests {
    private typealias Base = MPStorageSyncModelTests

    private struct Fixture {
        let list: MessageListModel
        let storage: MPStorageSyncModelTests.Fixture
        let positions: MPReadingPositions
    }

    /// A list over an MP storage model in `state` (`.off`: the option works on the app's positions alone).
    private static func make(
        state: MPStorageSyncState = .off, text: String = FakeMPStorageRemote.emptyDocument, darkTopic: Bool = true
    ) async throws -> Fixture {
        let storage = try await Base.make(
            thread: 7, state: state, copy: MPStorageCopy(post: 7, base: text), text: text, darkTopic: darkTopic
        )
        await storage.model.start()
        let positions = MPReadingPositions(
            account: Base.account, store: ReadingPositionStore(persistence: InMemoryReadingPositionPersistence())
        )
        let list = MessageListModel(source: FakePrivateMessages(), mpStorage: storage.model, readingPositions: positions)
        return Fixture(list: list, storage: storage, positions: positions)
    }

    private static let conversation = TopicID(category: .privateMessages, topic: 31)

    // MARK: The app's own position (item 2), MP storage off

    @Test func aGroupLeftAtPage3Of12SaysWhereStaysUnreadAndReopensThere() async throws {
        let fixture = try await Self.make()
        let thread = messageThread(31, group: true, pages: 12)
        #expect(fixture.list.flagLabel(for: thread) == nil)
        await fixture.list.reached(MPReachedMessage(page: 1, lastMessage: 140), in: thread)
        await fixture.list.reached(MPReachedMessage(page: 3, lastMessage: 340), in: thread)
        #expect(fixture.list.flagLabel(for: thread) == "⚑ 3 / 12")
        #expect(fixture.list.isNotFullyRead(thread) && fixture.list.showsUnread(thread))
        // HFR's own state stays what it is: the badge and the counts do not move.
        #expect(!fixture.list.isUnread(thread))
        let reader = try #require(fixture.list.reader(for: thread))
        #expect(reader.requested.page == 3 && reader.requested.anchor == 340 && reader.requested.numreponse == nil)
        // Kept in the app, for the next launch.
        #expect(await fixture.positions.positions()[Self.conversation]?.messageNumber == 340)
        // Nothing for the forum: the storage is off.
        #expect(await fixture.storage.remote.calls.filter { $0 == .save }.isEmpty)
    }

    @Test func theLastPageClearsTheMarkAndANewPageBringsItBack() async throws {
        let fixture = try await Self.make()
        let thread = messageThread(31, group: true, pages: 12)
        await fixture.list.reached(MPReachedMessage(page: 12, lastMessage: 1200), in: thread)
        #expect(!fixture.list.isNotFullyRead(thread) && !fixture.list.showsUnread(thread))
        #expect(fixture.list.flagLabel(for: thread) == "⚑ 12 / 12")
        // Someone posted on a 13th page: the row is unread again.
        #expect(fixture.list.isNotFullyRead(messageThread(31, group: true, pages: 13)))
    }

    @Test func anEarlierPageNeverMovesThePositionBack() async throws {
        let fixture = try await Self.make()
        let thread = messageThread(31, group: true, pages: 12)
        await fixture.list.reached(MPReachedMessage(page: 5, lastMessage: 540), in: thread)
        await fixture.list.reached(MPReachedMessage(page: 2, lastMessage: 240), in: thread)
        #expect(fixture.list.flagLabel(for: thread) == "⚑ 5 / 12")
        #expect(await fixture.positions.positions()[Self.conversation]?.page == 5)
    }

    @Test func aPositionStoredElsewhereShowsAfterAReload() async throws {
        let fixture = try await Self.make()
        // Another window, or another device through iCloud (LOT-172), moved it.
        #expect(await fixture.positions.advance(Self.conversation, to: ReadingPosition(page: 4, messageNumber: 440)))
        await fixture.list.reloadPositions()
        #expect(fixture.list.flagLabel(for: messageThread(31, group: true, pages: 6)) == "⚑ 4 / 6")
    }

    @Test func withTheOptionOffNothingIsReadOrWritten() async throws {
        let fixture = try await Self.make(darkTopic: false)
        let thread = messageThread(31, group: true, pages: 12)
        await fixture.list.reached(MPReachedMessage(page: 3, lastMessage: 340), in: thread)
        #expect(await fixture.positions.positions().isEmpty)
        #expect(fixture.list.flagLabel(for: thread) == nil && !fixture.list.showsUnread(thread))
        // Legacy's opening: the latest message.
        #expect(try #require(fixture.list.reader(for: thread)).requested.page == 12)
    }

    /// With the option off and the storage on, the flag moves but the app keeps no position and marks nothing unread (#1727); the
    /// flag's own behaviour is `MPStorageFlagMovesTests`.
    @Test func withTheOptionOffTheFlagLeavesNoAppPositionNorUnreadMark() async throws {
        let text = try Base.flagged([MPStorageMPFlag(topic: 31, pValue: "1", href: "t240", page: 2)])
        let fixture = try await Self.make(state: .on, text: text, darkTopic: false)
        let thread = messageThread(31, group: true, pages: 12)
        #expect(!fixture.list.isNotFullyRead(thread) && !fixture.list.showsUnread(thread))
        await fixture.list.reached(MPReachedMessage(page: 3, lastMessage: 340), in: thread)
        #expect(await fixture.positions.positions().isEmpty)
        #expect(!fixture.list.isNotFullyRead(thread))
    }

    /// A one-to-one conversation keeps no position either, option on (its flag side: `MPStorageFlagMovesTests`).
    @Test func aOneToOneConversationKeepsNoPositionWithTheOptionOn() async throws {
        let fixture = try await Self.make(state: .on)
        let thread = messageThread(30, pages: 12)
        await fixture.list.reached(MPReachedMessage(page: 3, lastMessage: 340), in: thread)
        #expect(await fixture.positions.positions().isEmpty)
        #expect(!fixture.list.showsUnread(thread))
    }
}
