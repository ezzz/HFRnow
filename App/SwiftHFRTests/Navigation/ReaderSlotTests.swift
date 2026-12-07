import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// #1537 (family R1 of #836): the reader of the selected row, written once for topics, Messages, search and À propos. These
/// tests pin the slot itself, then the #1533 bug on the lists that used to carry their own copy.
@MainActor
struct ReaderSlotTests {
    private let topicID = TopicID(category: .forum(13), topic: 1)

    private func makeSlot() -> ReaderSlot<String> { ReaderSlot(topicPages: FakeTopicPages()) }

    private func opening(page: Int = 1, atLast: Bool = false) -> TopicOpening {
        TopicOpening(target: ReaderTarget(source: .topic(topicID), page: page), atLastMessage: atLast)
    }

    @Test func theSameIdKeepsTheSameReader() throws {
        let slot = makeSlot()
        let first = try #require(slot.reader(id: "a", title: "A") { opening() })
        #expect(slot.reader(id: "a", title: "A") { Issue.record("the default must not run again"); return nil } === first)
        #expect(slot.model === first)
    }

    @Test func anotherIdBuildsAReaderAtItsDefaultOpening() throws {
        let slot = makeSlot()
        let first = try #require(slot.reader(id: "a", title: "A") { opening() })
        let second = try #require(slot.reader(id: "b", title: "B") { opening(page: 3, atLast: true) })
        #expect(second !== first)
        #expect(second.requested.page == 3)
        #expect(second.title == "B")
    }

    @Test func aRowWithNoPageBuildsNoReader() {
        let slot = makeSlot()
        #expect(slot.reader(id: "a", title: "A") { nil } == nil)
        #expect(slot.model == nil)
    }

    @Test func selectingAnotherIdClosesTheReadersLinksOpened() throws {
        let slot = makeSlot()
        let first = try #require(slot.reader(id: "a", title: "A") { opening() })
        first.follow(ReaderTarget(source: .topic(topicID), page: 4))
        let linked = try #require(first.linkedReader)
        linked.follow(ReaderTarget(source: .topic(topicID), page: 5))
        slot.selectionChanged(to: "b")
        #expect(first.linkedReader == nil)
        #expect(linked.linkedReader == nil)
        #expect(slot.model == nil)
    }

    @Test func selectingNoIdDropsTheReaderToo() throws {
        let slot = makeSlot()
        let first = try #require(slot.reader(id: "a", title: "A") { opening() })
        first.follow(ReaderTarget(source: .topic(topicID), page: 4))
        slot.selectionChanged(to: nil)
        #expect(first.linkedReader == nil)
        #expect(slot.model == nil)
    }

    @Test func selectingTheSameIdKeepsTheReaderAndItsLinkedReaders() throws {
        let slot = makeSlot()
        let first = try #require(slot.reader(id: "a", title: "A") { opening() })
        first.follow(ReaderTarget(source: .topic(topicID), page: 4))
        slot.selectionChanged(to: "a")
        #expect(slot.model === first)
        #expect(first.linkedReader != nil)
    }

    @Test func openingBumpsTheGenerationAndTheRequestedOpeningIsUsedOnce() throws {
        let slot = makeSlot()
        let first = try #require(slot.reader(id: "a", title: "A") { opening() })
        let generation = slot.generation
        slot.open(id: "a", at: opening(page: 7, atLast: true))
        #expect(slot.generation == generation + 1)
        #expect(slot.columnID(for: "a") == "a#\(generation + 1)")
        let opened = try #require(slot.reader(id: "a", title: "A") { opening() })
        #expect(opened !== first)
        #expect(opened.requested.page == 7)
        // Used once: another id, then this one again, goes back to the default.
        _ = slot.reader(id: "b", title: "B") { opening() }
        let again = try #require(slot.reader(id: "a", title: "A") { opening(page: 2) })
        #expect(again.requested.page == 2)
    }

    @Test func openingClosesTheReadersLinksOpened() throws {
        let slot = makeSlot()
        let first = try #require(slot.reader(id: "a", title: "A") { opening() })
        first.follow(ReaderTarget(source: .topic(topicID), page: 4))
        slot.open(id: "a", at: opening(page: 2))
        #expect(first.linkedReader == nil)
    }

    @Test func closingLinkedReadersKeepsTheReader() throws {
        let slot = makeSlot()
        let first = try #require(slot.reader(id: "a", title: "A") { opening() })
        first.follow(ReaderTarget(source: .topic(topicID), page: 4))
        slot.closeLinkedReaders()
        #expect(first.linkedReader == nil)
        #expect(slot.model === first)
    }

    @Test func resettingForgetsTheReaderAndThePendingOpening() throws {
        let slot = makeSlot()
        _ = slot.reader(id: "a", title: "A") { opening() }
        slot.open(id: "a", at: opening(page: 7))
        slot.reset()
        let fresh = try #require(slot.reader(id: "a", title: "A") { opening(page: 2) })
        #expect(fresh.requested.page == 2)
    }

    /// #1533: choosing another conversation closes the readers a link of the previous one pushed (the topic lists did, #1089).
    @Test func choosingAnotherConversationClosesTheReadersLinksOpened() throws {
        let model = MessageListModel(source: FakePrivateMessages())
        let first = messageThread(1)
        model.selected = first
        let reader = try #require(model.reader(for: first))
        reader.follow(ReaderTarget(source: .topic(TopicID(category: .privateMessages, topic: 1)), page: 4))
        #expect(reader.linkedReader != nil)
        model.selected = messageThread(2)
        #expect(reader.linkedReader == nil)
        #expect(model.reader(for: messageThread(2)) !== reader)
    }

    /// The same for a result of the search, whose reader was dropped without closing what a link pushed.
    @Test func choosingAnotherResultClosesTheReadersLinksOpened() throws {
        let model = ForumSearchModel(source: FakeSearchSource())
        let first = topicSummary(1)
        model.selected = first
        let reader = try #require(model.reader(for: first))
        reader.follow(ReaderTarget(source: .topic(topicID), page: 4))
        #expect(reader.linkedReader != nil)
        model.selected = nil
        #expect(reader.linkedReader == nil)
    }
}
