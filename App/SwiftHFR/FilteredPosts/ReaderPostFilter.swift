import HFRClient
import HFRModels
import Observation

// Port of HFRswift/Swift/MessagesView.swift (the favourite post filter mode: `favoritePostFilterResult`, :3210-3213, :3457-3464,
// `advanceToNextFavoritePostFilterResults`, :4794-4818) @ 87fe0d1c. Differences: none
// (the page's own « Résultats suivants » link, a leftover the Swift app does not follow, `ObjCTopicToolbarHTMLBuilder.m:14-16`, is not
// drawn). GAP-036, GAP-067, #2031.
/// The filter mode of a reader: the batch it stands for and « Résultats suivants ». `TopicReaderModel` shows the batch; the first run,
/// from a favourite's menu, is `FilteredPostsModel`'s.
///
/// The mode lasts as long as the reader, as legacy's: a page picked in the « … » menu shows that page, under the same title line and
/// over the same « Résultats suivants », which goes on from the batch.
@MainActor
@Observable
final class ReaderPostFilter {
    /// The latest batch: the reader's title line and where the next one starts.
    private(set) var result: FilteredPostsResult
    /// « Résultats suivants » is reading pages.
    private(set) var isAdvancing = false
    /// A failure of « Résultats suivants », shown in an alert (« Filtre impossible »).
    private(set) var errorMessage: String?

    @ObservationIgnored private let services: FilteredPostsServices
    @ObservationIgnored private var task: Task<Result<FilteredPostsResult?, FilteredPostsError>, Never>?
    /// Bumped by every run and by `cancel()`, so a stopped run never delivers.
    @ObservationIgnored private var generation = 0

    /// The mode opened on `result`; `services` reads the next batches.
    init(result: FilteredPostsResult, services: FilteredPostsServices) {
        self.result = result
        self.services = services
    }

    /// What a run of « Résultats suivants » gave.
    enum Step: Equatable {
        /// A new batch: `result` holds it.
        case batch
        /// The topic has no other post to keep.
        case nothingLeft
        /// A failure (`errorMessage`), a stopped run, or none to start.
        case none
    }

    /// « Résultats suivants » can run: the topic is not finished and no run is going.
    var canAdvance: Bool { !result.isFinished && !isAdvancing }

    /// Reads the batch after the one shown, from the page after the last one read. A failure leaves the batch and can be tried again.
    func advance() async -> Step {
        guard canAdvance else { return .none }
        errorMessage = nil
        isAdvancing = true
        generation += 1
        let mine = generation
        let services = self.services
        let shown = result
        let task = Task {
            await services.read(topic: shown.topic, title: shown.page.title, page: shown.endPage + 1, after: nil)
        }
        self.task = task
        let outcome = await task.value
        guard mine == generation else { return .none }
        self.task = nil
        isAdvancing = false
        switch outcome {
        case .success(let batch):
            guard let batch else { return .none }
            guard !batch.page.messages.isEmpty else {
                result = shown.markingFinished()
                return .nothingLeft
            }
            result = batch
            return .batch
        case .failure(let error):
            errorMessage = FilteredPostsModel.message(for: error)
            return .none
        }
    }

    /// Stops the run in flight: the reader goes away.
    func cancel() {
        task?.cancel()
        task = nil
        generation += 1
        isAdvancing = false
    }

    /// Hides the failure alert.
    func dismissError() { errorMessage = nil }
}
