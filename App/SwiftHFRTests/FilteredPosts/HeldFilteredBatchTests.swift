import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// #2031: a run that ends while something is being written in the column waits: its batch would replace the reader, and destroy the
/// composer with a send in flight or a reply HFR did not confirm.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct HeldFilteredBatchTests {
    private struct Column {
        let model: NavigationModel
        /// The reader of another topic, open while the run reads.
        let reader: TopicReaderModel
        let gate: ReaderGate
    }

    private let row = TopicSummary(
        topicID: filterTopic, title: "Sujet", path: "/forum2.php?config=hfr.inc&cat=13&post=28563&page=2", pageCount: 9
    )
    private let other = TopicSummary(
        topicID: TopicID(category: .forum(13), topic: 99), title: "Autre", path: "/forum2.php?config=hfr.inc&cat=13&post=99&page=1",
        pageCount: 1
    )

    /// A run started on `row`, then another topic opened over it; the run ends when `gate` opens.
    private func column() async throws -> Column {
        let gate = ReaderGate()
        let source = FakeFilteredSource { page, _, _ in
            await gate.wait()
            return filteredBatch(start: page, end: page)
        }
        let model = NavigationModel(
            dataSource: FakeDataSource(), topicPages: FakeTopicPages(),
            filteredPosts: FilteredPostsServices(source: source, criteria: { FilteredPostsCriteria() }, normalizer: PlainNormalizer()),
            startupSource: .favorites
        )
        model.filtering.start(opening: row)
        await gate.untilArrived()
        model.selectedTopic = other
        return Column(model: model, reader: try #require(model.reader(for: other)), gate: gate)
    }

    private func finishRun(_ column: Column) async {
        await column.gate.open()
        await column.model.filtering.settle()
    }

    /// The reader of `other` is still the column's, whatever was scheduled meanwhile.
    private func isHeld(_ column: Column) async -> Bool {
        for _ in 0..<20 { await Task.yield() }
        return column.model.readerSlot.model === column.reader && column.model.selectedTopic == other
    }

    private func opened(_ column: Column) async -> Bool {
        await until { column.model.readerSlot.showsFilter(id: row.id) && column.model.selectedTopic == row }
    }

    @Test func theBatchWaitsForTheReadersComposer() async throws {
        let column = try await column()
        column.reader.composer(.reply, isOpen: true)
        await finishRun(column)
        #expect(await isHeld(column))
        column.reader.composer(.reply, isOpen: false)
        #expect(await opened(column))
    }

    @Test func theBatchWaitsForAComposerOverALinkedReader() async throws {
        let column = try await column()
        column.reader.follow(ReaderTarget(source: .topic(readerTopic), page: 4))
        let linked = try #require(column.reader.linkedReader)
        linked.composer(.edit, isOpen: true)
        await finishRun(column)
        #expect(await isHeld(column))
        #expect(column.reader.linkedReader === linked)
        linked.composer(.edit, isOpen: false)
        #expect(await opened(column))
    }

    /// A quote being fetched, then the composer it opens.
    @Test func theBatchWaitsForAComposerBeingPrepared() async throws {
        let column = try await column()
        column.reader.isLoadingQuote = true
        await finishRun(column)
        #expect(await isHeld(column))
        column.reader.pendingReply = ReplyRequest()
        column.reader.isLoadingQuote = false
        #expect(await isHeld(column))
        _ = column.reader.takePendingReply()
        column.reader.composer(.reply, isOpen: true)
        #expect(await isHeld(column))
        column.reader.composer(.reply, isOpen: false)
        #expect(await opened(column))
    }

    /// The toast of the reply just sent follows to the reader that takes the place.
    @Test func theSentenceOfAConfirmedReplyIsNotLost() async throws {
        let column = try await column()
        column.reader.composer(.reply, isOpen: true)
        await finishRun(column)
        column.reader.writeOutcome = ReaderWriteOutcome(closing: .sent(replyConfirmed))
        column.reader.composer(.reply, isOpen: false)
        #expect(await opened(column))
        #expect(column.model.readerSlot.model?.replyConfirmation == ReplyComposerModel.sentToast)
    }

    /// A write that may have gone (a delete HFR did not confirm): the member checks the topic; the batch opens on the way back to the
    /// list.
    @Test func anUnconfirmedWriteKeepsItsTopicUntilTheMemberLeavesIt() async throws {
        let column = try await column()
        column.reader.composer(.reply, isOpen: true)
        await finishRun(column)
        column.reader.writeOutcome = .toCheck
        column.reader.composer(.reply, isOpen: false)
        #expect(await isHeld(column))
        column.model.selectedTopic = nil
        #expect(await opened(column))
    }

    @Test func anotherTopicChosenMeanwhileDropsTheBatch() async throws {
        let column = try await column()
        column.reader.composer(.reply, isOpen: true)
        await finishRun(column)
        #expect(await isHeld(column))
        column.model.selectedTopic = row
        for _ in 0..<20 { await Task.yield() }
        #expect(column.model.selectedTopic == row && !column.model.readerSlot.showsFilter(id: row.id))
    }

    @Test func aNewSessionDropsTheBatch() async throws {
        let column = try await column()
        column.reader.composer(.reply, isOpen: true)
        await finishRun(column)
        #expect(await isHeld(column))
        column.model.cancelFiltering()
        column.reader.composer(.reply, isOpen: false)
        #expect(await isHeld(column))
    }

    /// A delete has no composer: the reader waits for its answer all the same.
    @Test func aDeleteInFlightHoldsTheBatch() async throws {
        let column = try await column()
        let gate = ReaderGate()
        let poster = ScriptedPoster([.failure(.unconfirmed(.transport(.timedOut)))], gate: gate)
        let writes = MessageWriteModel(reader: column.reader, services: ComposerFixture.services(poster: poster))
        let link = url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=13&post=99&numreponse=7&page=1&p=1")
        let target = try #require(EditTarget(link: link, post: 7, topic: other.topicID))
        let deleting = Task { await writes.confirmDelete(target) }
        await gate.untilArrived()
        await finishRun(column)
        #expect(await isHeld(column))
        await gate.open()
        await deleting.value
        writes.failure = nil
        #expect(await isHeld(column), "the member checks whether the message is gone")
    }
}
