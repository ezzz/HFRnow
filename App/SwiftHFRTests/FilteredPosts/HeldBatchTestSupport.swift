import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// A column of the topic list where a run started on `row`, then another topic was opened over it; the run ends with `finishRun()`.
@MainActor
struct HeldBatchColumn {
    let model: NavigationModel
    /// The reader of `other`, open while the run reads.
    let reader: TopicReaderModel
    let gate: ReaderGate
    let source: FakeFilteredSource

    static let row = TopicSummary(
        topicID: filterTopic, title: "Sujet", path: "/forum2.php?config=hfr.inc&cat=13&post=28563&page=2", pageCount: 9
    )
    static let other = TopicSummary(
        topicID: TopicID(category: .forum(13), topic: 99), title: "Autre", path: "/forum2.php?config=hfr.inc&cat=13&post=99&page=1",
        pageCount: 1
    )

    static func make() async throws -> HeldBatchColumn {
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
        model.heldBatchDelay = .zero
        model.filtering.start(opening: row)
        await gate.untilArrived()
        model.selectedTopic = other
        return HeldBatchColumn(model: model, reader: try #require(model.reader(for: other)), gate: gate, source: source)
    }

    func finishRun() async {
        await gate.open()
        await model.filtering.settle()
    }

    /// The reader of `other` is still the column's, whatever was scheduled meanwhile.
    func isHeld() async -> Bool {
        for _ in 0..<20 { await Task.yield() }
        return model.readerSlot.model === reader && model.selectedTopic == Self.other
    }

    /// The filtered posts of `row` have taken the column.
    func opened() async -> Bool {
        await until { model.readerSlot.showsFilter(id: Self.row.id) && model.selectedTopic == Self.row }
    }
}
