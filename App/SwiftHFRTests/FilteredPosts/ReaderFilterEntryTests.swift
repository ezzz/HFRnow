import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// « Filtrer les posts » in the reader's « … » menu from every host (#1554): a public topic with a number gets it, a private
/// conversation and a page not loaded yet do not, and a host's own start (a row's resume position) wins over the root's.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct ReaderFilterEntryTests {
    private func page(_ topic: TopicID?, current: Int = 3, max: Int = 9) -> ReaderPage {
        ReaderPage(topicID: topic, title: "Sujet", currentPage: current, maxPage: max, messages: [])
    }

    private func model(_ source: FakeFilteredSource) -> FilteredPostsModel {
        FilteredPostsModel(
            services: FilteredPostsServices(source: source, criteria: { FilteredPostsCriteria() }, normalizer: LiveContentNormalizer())
        )
    }

    @Test func aPublicTopicStartsOnThePageShown() {
        let start = ReaderFilterEntry.start(for: page(filterTopic))
        #expect(start == ReaderFilterEntry.Start(topic: filterTopic, title: "Sujet", page: 3, maxPage: 9))
    }

    @Test func aPrivateConversationAPageWithoutANumberAndNoPageOfferNothing() {
        #expect(ReaderFilterEntry.start(for: page(TopicID(category: .privateMessages, topic: 77))) == nil)
        #expect(ReaderFilterEntry.start(for: page(nil)) == nil)
        #expect(ReaderFilterEntry.start(for: nil) == nil)
    }

    /// Every host without a start of its own (search, Plus, a followed link, the sidebar) gets the root's filter.
    @Test func aHostWithoutItsOwnStartGetsTheRootsFilterForAPublicTopic() async {
        let source = FakeFilteredSource { page, _, _ in filteredBatch(start: page, end: page) }
        let root = model(source)
        let action = ReaderFilterEntry.action(explicit: nil, fallback: root, page: page(filterTopic))
        #expect(action != nil)
        action?()
        await root.settle()
        #expect(source.calls.map(\.page) == [3])
        #expect(source.calls.map(\.topic) == [filterTopic])
    }

    @Test func noFilterMeansNoEntryAndAMessagesHostKeepsItOut() {
        let root = model(FakeFilteredSource { page, _, _ in filteredBatch(start: page, end: page) })
        #expect(ReaderFilterEntry.action(explicit: nil, fallback: nil, page: page(filterTopic)) == nil, "the offline copy")
        #expect(ReaderFilterEntry.action(explicit: nil, fallback: root, page: page(TopicID(category: .privateMessages, topic: 1))) == nil)
        #expect(ReaderFilterEntry.action(explicit: nil, fallback: root, page: nil) == nil, "not loaded yet")
    }

    @Test func aHostsOwnStartWinsAndTheRootIsNotRun() async {
        let source = FakeFilteredSource { page, _, _ in filteredBatch(start: page, end: page) }
        let root = model(source)
        var ran = false
        let action = ReaderFilterEntry.action(explicit: { ran = true }, fallback: root, page: page(filterTopic))
        action?()
        #expect(ran)
        #expect(source.calls.isEmpty)
    }

    @Test func busyReadsTheModelTheEntryRunsOn() async {
        let gate = AsyncGate()
        let source = FakeFilteredSource { page, _, _ in await gate.wait(); return filteredBatch(start: page, end: page) }
        let root = model(source)
        #expect(!ReaderFilterEntry.isBusy(explicit: nil, explicitBusy: true, fallback: root), "the host's busy flag is not the root's")
        ReaderFilterEntry.action(explicit: nil, fallback: root, page: page(filterTopic))?()
        #expect(ReaderFilterEntry.isBusy(explicit: nil, explicitBusy: false, fallback: root))
        #expect(ReaderFilterEntry.isBusy(explicit: {}, explicitBusy: true, fallback: root))
        await gate.open()
        await root.settle()
    }
}
