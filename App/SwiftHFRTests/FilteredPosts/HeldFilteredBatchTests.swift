import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// #2031: a run that ends while something is being written in the column waits: its batch would replace the reader, and destroy the
/// composer with a send in flight or a reply HFR did not confirm.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct HeldFilteredBatchTests {
    @Test func theBatchWaitsForTheReadersComposer() async throws {
        let column = try await HeldBatchColumn.make()
        column.reader.composer(.reply, isOpen: true)
        await column.finishRun()
        #expect(await column.isHeld())
        column.reader.composer(.reply, isOpen: false)
        #expect(await column.opened())
    }

    @Test func theBatchWaitsForAComposerOverALinkedReader() async throws {
        let column = try await HeldBatchColumn.make()
        column.reader.follow(ReaderTarget(source: .topic(readerTopic), page: 4))
        let linked = try #require(column.reader.linkedReader)
        linked.composer(.edit, isOpen: true)
        await column.finishRun()
        #expect(await column.isHeld())
        #expect(column.reader.linkedReader === linked)
        linked.composer(.edit, isOpen: false)
        #expect(await column.opened())
    }

    /// A quote being fetched, then the composer it opens.
    @Test func theBatchWaitsForAComposerBeingPrepared() async throws {
        let column = try await HeldBatchColumn.make()
        column.reader.isLoadingQuote = true
        await column.finishRun()
        #expect(await column.isHeld())
        column.reader.pendingReply = ReplyRequest()
        column.reader.isLoadingQuote = false
        #expect(await column.isHeld())
        _ = column.reader.takePendingReply()
        column.reader.composer(.reply, isOpen: true)
        #expect(await column.isHeld())
        column.reader.composer(.reply, isOpen: false)
        #expect(await column.opened())
    }

    /// The toast of the reply just sent follows to the reader that takes the place.
    @Test func theSentenceOfAConfirmedReplyIsNotLost() async throws {
        let column = try await HeldBatchColumn.make()
        column.reader.composer(.reply, isOpen: true)
        await column.finishRun()
        column.reader.writeOutcome = ReaderWriteOutcome(closing: .sent(replyConfirmed))
        column.reader.composer(.reply, isOpen: false)
        #expect(await column.opened())
        #expect(column.model.readerSlot.model?.replyConfirmation == ReplyComposerModel.sentToast)
    }

    /// A write that may have gone (a delete HFR did not confirm): the member checks the topic; the batch opens on the way back to the
    /// list.
    @Test func anUnconfirmedWriteKeepsItsTopicUntilTheMemberLeavesIt() async throws {
        let column = try await HeldBatchColumn.make()
        column.reader.composer(.reply, isOpen: true)
        await column.finishRun()
        column.reader.writeOutcome = .toCheck
        column.reader.composer(.reply, isOpen: false)
        #expect(await column.isHeld())
        column.model.selectedTopic = nil
        #expect(await column.opened())
    }

    /// Two columns have no way back to the list: the list says that the batch waits, and the filter's own entry opens it, read already.
    @Test func theFiltersEntryOpensTheBatchAnUnconfirmedReplyHolds() async throws {
        let column = try await HeldBatchColumn.make()
        let filtering = column.model.filtering
        column.reader.composer(.reply, isOpen: true)
        await column.finishRun()
        #expect(await column.isHeld())
        #expect(filtering.statusMessage == nil, "it opens by itself when the composer closes")
        column.reader.writeOutcome = .toCheck
        column.reader.composer(.reply, isOpen: false)
        #expect(await column.isHeld())
        #expect(filtering.statusMessage == FilteredPostsModel.batchWaits)
        filtering.start(opening: HeldBatchColumn.row)
        #expect(column.model.readerSlot.showsFilter(id: HeldBatchColumn.row.id) && column.model.selectedTopic == HeldBatchColumn.row)
        #expect(column.source.calls.count == 1 && !filtering.isRunning && filtering.statusMessage == nil)
    }

    /// The topic chosen opens; the batch is not lost, and the list says how to open it.
    @Test func anotherTopicChosenMeanwhileKeepsTheBatchForTheFiltersEntry() async throws {
        let column = try await HeldBatchColumn.make()
        let filtering = column.model.filtering
        column.reader.writeOutcome = .toCheck
        await column.finishRun()
        #expect(await column.isHeld())
        filtering.dismissStatus()
        let third = TopicSummary(
            topicID: TopicID(category: .forum(13), topic: 98), title: "Encore", path: "/forum2.php?config=hfr.inc&cat=13&post=98&page=1",
            pageCount: 1
        )
        column.model.selectedTopic = third
        let chosen = try #require(column.model.reader(for: third))
        for _ in 0..<20 { await Task.yield() }
        #expect(column.model.readerSlot.model === chosen && column.model.selectedTopic == third)
        #expect(filtering.statusMessage == FilteredPostsModel.batchWaits)
        // It never comes by itself any more, even back on the list.
        column.model.selectedTopic = nil
        for _ in 0..<20 { await Task.yield() }
        #expect(column.model.selectedTopic == nil)
        filtering.start(opening: HeldBatchColumn.row)
        #expect(column.model.readerSlot.showsFilter(id: HeldBatchColumn.row.id) && column.source.calls.count == 1)
    }

    /// One batch at a time: the older one does not open while the new run reads.
    @Test func anotherRunDropsTheBatchThatWaits() async throws {
        let column = try await HeldBatchColumn.make()
        column.reader.writeOutcome = .toCheck
        await column.finishRun()
        #expect(await column.isHeld())
        let gate = ReaderGate()
        column.source.handler = { page, _, _ in
            await gate.wait()
            return filteredBatch(start: page, end: page)
        }
        column.model.filtering.start(opening: HeldBatchColumn.other)
        await gate.untilArrived()
        #expect(await column.isHeld())
        #expect(column.model.filtering.statusMessage == nil && column.model.filtering.isRunning)
        await gate.open()
        await column.model.filtering.settle()
        #expect(await until { column.model.readerSlot.showsFilter(id: HeldBatchColumn.other.id) })
    }

    @Test func aNewSessionDropsTheBatch() async throws {
        let column = try await HeldBatchColumn.make()
        column.reader.composer(.reply, isOpen: true)
        await column.finishRun()
        #expect(await column.isHeld())
        column.model.cancelFiltering()
        column.reader.composer(.reply, isOpen: false)
        #expect(await column.isHeld())
    }

    /// A delete has no composer: the reader waits for its answer all the same.
    @Test func aDeleteInFlightHoldsTheBatch() async throws {
        let column = try await HeldBatchColumn.make()
        let gate = ReaderGate()
        let poster = ScriptedPoster([.failure(.unconfirmed(.transport(.timedOut)))], gate: gate)
        let writes = MessageWriteModel(reader: column.reader, services: ComposerFixture.services(poster: poster))
        let link = url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=13&post=99&numreponse=7&page=1&p=1")
        let target = try #require(EditTarget(link: link, post: 7, topic: HeldBatchColumn.other.topicID))
        let deleting = Task { await writes.confirmDelete(target) }
        await gate.untilArrived()
        await column.finishRun()
        #expect(await column.isHeld())
        await gate.open()
        await deleting.value
        writes.failure = nil
        #expect(await column.isHeld(), "the member checks whether the message is gone")
    }
}
