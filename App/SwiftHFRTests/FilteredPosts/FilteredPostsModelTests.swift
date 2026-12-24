import Foundation
import HFRClient
import HFRModels
import HFRParsing
import HFRStorage
@testable import SwiftHFR
import Testing

/// A scripted post filter source: each batch request is answered by a closure and recorded.
final class FakeFilteredSource: FilteredPostsSource, @unchecked Sendable {
    typealias Handler = @Sendable (Int, Int?, @escaping @Sendable (FilteredPostsProgress) async -> Void) async throws(FilteredPostsError)
        -> FilteredPostsBatch

    struct Call: Equatable {
        let topic: TopicID
        let page: Int
        let after: Int?
        let criteria: FilteredPostsCriteria
    }

    private let lock = NSLock()
    private var recorded: [Call] = []
    private var storedHandler: Handler

    init(handler: @escaping Handler) { storedHandler = handler }

    var handler: Handler {
        get { lock.withLock { storedHandler } }
        set { lock.withLock { storedHandler = newValue } }
    }

    var calls: [Call] { lock.withLock { recorded } }

    func batch(
        in topic: TopicID, from page: Int, after message: Int?, criteria: FilteredPostsCriteria,
        progress: @escaping @Sendable (FilteredPostsProgress) async -> Void
    ) async throws(FilteredPostsError) -> FilteredPostsBatch {
        lock.withLock { recorded.append(Call(topic: topic, page: page, after: message, criteria: criteria)) }
        return try await handler(page, message, progress)
    }
}

let filterTopic = TopicID(category: .forum(13), topic: 28563)

/// A batch of `posts` messages (numbered from `page * 100`) read from `start` to `end`.
func filteredBatch(start: Int, end: Int, posts: Int = 2, maxPage: Int = 9, finished: Bool = false) -> FilteredPostsBatch {
    let kept = (0..<posts).map { index in
        FilteredPost(
            page: start,
            block: MessageBlock(numreponse: start * 100 + index, author: "auteur", dateText: "27-10-2026", contentHTML: "<p>x</p>"),
            quotes: []
        )
    }
    return FilteredPostsBatch(posts: kept, startPage: start, endPage: end, maxPage: maxPage, isFinished: finished)
}

/// A normalizer that cancels the run's task while it normalizes the first message, so the cancellation always lands
/// mid-batch and no thread waits for a signal. It checks that normalization stops (`result(of:)`'s own cancellation check);
/// the generation guard of `cancel()` is covered by the gated tests.
final class CancellingNormalizer: MessageContentNormalizing, @unchecked Sendable {
    private let lock = NSLock()
    private var run: Task<Void, Never>?
    private var calls = 0

    /// The run to cancel at the first message.
    func cancel(_ run: Task<Void, Never>?) { lock.withLock { self.run = run } }

    /// Messages normalized so far.
    var normalizedCount: Int { lock.withLock { calls } }

    func normalize(contentHTML: String, pageURL: URL) throws(ParsingError) -> MessageContent {
        let toCancel: Task<Void, Never>? = lock.withLock {
            calls += 1
            return calls == 1 ? run : nil
        }
        toCancel?.cancel()
        return MessageContent(html: contentHTML)
    }
}

/// What a run hands over (`onResult`): the row and the filter mode its reader opens in.
@MainActor
final class OpenedFilters {
    private(set) var rows: [TopicSummary] = []
    private(set) var filters: [ReaderPostFilter] = []
    var result: FilteredPostsResult? { filters.last?.result }

    init(_ model: FilteredPostsModel) {
        model.onResult = { [weak self] row, filter in
            self?.rows.append(row)
            self?.filters.append(filter)
        }
    }
}

extension FilteredPostsModel {
    /// Returns when the latest run has ended, whatever it delivered; resumed by the run's own completion, never by polling.
    func settle() async {
        await lastRun?.value
    }
}

@MainActor @Suite(.timeLimit(.minutes(5)))
struct FilteredPostsModelTests {
    private struct PassNormalizer: MessageContentNormalizing {
        func normalize(contentHTML: String, pageURL: URL) throws(ParsingError) -> MessageContent {
            MessageContent(html: contentHTML)
        }
    }

    private func model(_ source: FakeFilteredSource, criteria: FilteredPostsCriteria = FilteredPostsCriteria()) -> FilteredPostsModel {
        FilteredPostsModel(services: FilteredPostsServices(source: source, criteria: { criteria }, normalizer: PassNormalizer()))
    }

    private func settle(_ model: FilteredPostsModel) async {
        await model.settle()
    }

    @Test func aRunHandsTheBatchOverWithLegacysSubtitleAndAsksForTheCriteriaOfTheSettings() async {
        let criteria = FilteredPostsCriteria(minimumQuoteCount: 5, pseudo: "moi", allowlist: ["ami"], includesAllowlist: false)
        let source = FakeFilteredSource { _, _, _ in filteredBatch(start: 3, end: 4, posts: 3) }
        let model = model(source, criteria: criteria)
        let opened = OpenedFilters(model)
        model.start(topic: filterTopic, title: "Sujet", page: 3, after: 77)
        #expect(model.isRunning)
        await settle(model)
        #expect(source.calls == [.init(topic: filterTopic, page: 3, after: 77, criteria: criteria)])
        #expect(opened.result?.subtitle == "3 posts | 3 à 4")
        #expect(opened.result?.page.messages.map(\.numreponse) == [300, 301, 302])
        #expect(opened.result?.page.currentPage == 4)
        #expect(model.progress == nil)
        #expect(model.errorMessage == nil)
    }

    @Test func aSinglePageBatchSaysOnePage() async {
        let model = model(FakeFilteredSource { _, _, _ in filteredBatch(start: 3, end: 3, posts: 1) })
        let opened = OpenedFilters(model)
        model.start(topic: filterTopic, title: "Sujet", page: 3, after: nil)
        await settle(model)
        #expect(opened.result?.subtitle == "1 post | 3")
    }

    @Test func progressIsShownWhileTheRunReadsPagesAndReadsLikeLegacy() async {
        let gate = ReaderGate()
        let source = FakeFilteredSource { _, _, progress in
            await progress(FilteredPostsProgress(page: 4, maxPage: 9, resultCount: 12))
            await gate.wait()
            return filteredBatch(start: 3, end: 4)
        }
        let model = model(source)
        model.start(topic: filterTopic, title: "Sujet", page: 3, after: nil)
        await gate.untilArrived()
        #expect(model.progress == FilteredPostsProgress(page: 4, maxPage: 9, resultCount: 12))
        #expect(model.bannerText == "12 posts | page 4/9")
        await gate.open()
        await settle(model)
        #expect(model.bannerText == nil)
    }

    @Test func aRunThatKeepsNothingSaysSoAndShowsNoResult() async {
        let model = model(FakeFilteredSource { _, _, _ in filteredBatch(start: 3, end: 5, posts: 0) })
        let opened = OpenedFilters(model)
        model.start(topic: filterTopic, title: "Sujet", page: 3, after: nil)
        await settle(model)
        #expect(opened.result == nil)
        #expect(model.statusMessage == "Aucun post n'a été trouvé")
        model.dismissStatus()
        #expect(model.bannerText == nil)
    }

    @Test func cancellingAFirstRunShowsNothingAndNoError() async {
        let gate = ReaderGate()
        let source = FakeFilteredSource { _, _, _ in
            await gate.wait()
            return filteredBatch(start: 1, end: 1)
        }
        let model = model(source)
        let opened = OpenedFilters(model)
        model.start(topic: filterTopic, title: "Sujet", page: 1, after: nil)
        await gate.untilArrived()
        model.cancel()
        let stale = model.lastRun
        await gate.open()
        await stale?.value
        #expect(!model.isRunning)
        #expect(opened.result == nil)
        #expect(model.errorMessage == nil)
        #expect(model.statusMessage == nil)
    }

    @Test func aRunCancelledWhileItsBatchIsBeingNormalizedNeverDelivers() async {
        let canceller = CancellingNormalizer()
        let services = FilteredPostsServices(
            source: FakeFilteredSource { _, _, _ in filteredBatch(start: 1, end: 1, posts: 3) },
            criteria: { FilteredPostsCriteria() }, normalizer: canceller
        )
        let model = FilteredPostsModel(services: services)
        let opened = OpenedFilters(model)
        model.start(topic: filterTopic, title: "Sujet", page: 1, after: nil)
        // The run cannot start before this test first suspends, so the handle is set before the first message.
        canceller.cancel(model.lastRun)
        await model.settle()
        #expect(canceller.normalizedCount == 1)
        #expect(opened.result == nil)
        #expect(model.statusMessage == nil)
        #expect(model.errorMessage == nil)
        #expect(!model.isRunning)
    }

    /// The transport answered `.cancelled` while nothing cancelled the run (#1191): it is asked once more.
    @Test func aCancellationNobodyAskedForIsRetriedOnce() async {
        let calls = ReaderCallCounter()
        let model = model(FakeFilteredSource { _, _, _ throws(FilteredPostsError) in
            if calls.next() == 1 { throw .network(.cancelled) }
            return filteredBatch(start: 1, end: 1)
        })
        let opened = OpenedFilters(model)
        model.start(topic: filterTopic, title: "Sujet", page: 1, after: nil)
        await settle(model)
        #expect(calls.calls == 2)
        #expect(opened.result?.page.messages.count == 2)
        #expect(model.errorMessage == nil)
    }

    /// Twice: a failure the member sees, never a banner that vanishes with no result and no message (#1191).
    @Test func aCancellationNobodyAskedForIsAFailure() async {
        let calls = ReaderCallCounter()
        let model = model(FakeFilteredSource { _, _, _ throws(FilteredPostsError) in
            _ = calls.next()
            throw .network(.cancelled)
        })
        let opened = OpenedFilters(model)
        model.start(topic: filterTopic, title: "Sujet", page: 1, after: nil)
        await settle(model)
        #expect(calls.calls == 2)
        #expect(!model.isRunning && opened.result == nil)
        #expect(model.errorMessage == "Une page n'a pas pu être lue.")
    }

    @Test func aSecondStartWhileRunningIsIgnored() async {
        let gate = ReaderGate()
        let source = FakeFilteredSource { _, _, _ in
            await gate.wait()
            return filteredBatch(start: 1, end: 1)
        }
        let model = model(source)
        model.start(topic: filterTopic, title: "Sujet", page: 1, after: nil)
        await gate.untilArrived()
        model.start(topic: filterTopic, title: "Autre", page: 5, after: nil)
        await gate.open()
        await settle(model)
        #expect(source.calls.map(\.page) == [1])
        #expect(model.title == "Sujet")
    }

    @Test func aFailureIsShownInFrenchAndDismissed() async {
        let model = model(FakeFilteredSource { _, _, _ throws(FilteredPostsError) in throw .network(.offline) })
        let opened = OpenedFilters(model)
        model.start(topic: filterTopic, title: "Sujet", page: 1, after: nil)
        await settle(model)
        #expect(model.errorMessage == "Pas de connexion. Réessayez une fois connecté.")
        #expect(opened.result == nil)
        model.dismissError()
        #expect(model.errorMessage == nil)
    }
}
