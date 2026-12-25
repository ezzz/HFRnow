import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRParsing
import Observation

/// One batch of filtered messages as the reader's filter mode shows it (legacy `FavoritePostFilterResult`,
/// `HFRswift/Swift/FavoritePostFilterService.swift:21-49` @ 2440d79).
struct FilteredPostsResult: Equatable, Sendable {
    /// The topic filtered.
    let topic: TopicID
    /// The kept messages, normalized, as one reader page (`currentPage` is the last page read).
    let page: ReaderPage
    /// First and last page read for this batch.
    let startPage: Int
    let endPage: Int
    /// The topic's last page.
    let maxPage: Int
    /// The last page of the topic was read: there is nothing after this batch.
    let isFinished: Bool

    /// Messages kept in this batch.
    var count: Int { page.messages.count }

    /// Legacy's subtitle: "N posts | 3" or "N posts | 3 à 5".
    var subtitle: String {
        let pages = startPage == endPage ? "\(startPage)" : "\(startPage) à \(endPage)"
        return "\(FilteredPostsModel.countText(count)) | \(pages)"
    }

    /// Page `page` of `topic` at message `post`, with its `#t<numreponse>` anchor (HFR-PROTOCOL R5, `HFREndpoint.topicPage`).
    static func permalink(of post: Int, page: Int, in topic: TopicID) -> URL? {
        try? HFREndpoint.topicPage(topic: topic, page: page, anchor: post).url
    }

    /// The batch with nothing left after it.
    func markingFinished() -> FilteredPostsResult {
        FilteredPostsResult(
            topic: topic, page: page, startPage: startPage, endPage: endPage, maxPage: maxPage, isFinished: true
        )
    }
}

/// The post filter's first run (LOT-114): from a favourite's menu, its progress, and the batch handed to the reader that opens on it
/// (`onResult`, #2031), whose « Résultats suivants » is `ReaderPostFilter`'s. The pages are read by `FilteredPostsSource` (LOT-093),
/// cookie-less.
///
/// One run at a time. A cancelled or superseded run never delivers (same rule as the reader's loads, issue #108).
@MainActor
@Observable
final class FilteredPostsModel {
    /// Where the run stands; nil when none is in progress.
    private(set) var progress: FilteredPostsProgress?
    /// A run is reading pages: another cannot start.
    private(set) var isRunning = false
    /// An information the user dismisses (legacy `favoritePostFilterStatusMessage`, "Aucun post n'a été trouvé").
    private(set) var statusMessage: String?
    /// A failure, shown in an alert (legacy "Filtre impossible").
    private(set) var errorMessage: String?
    /// Title of the topic being filtered.
    private(set) var title = ""
    /// The menu entry was picked on a row: whether its batch, already read, waits and opens now, with no new run.
    @ObservationIgnored var onReopen: @MainActor (TopicSummary) -> Bool = { _ in false }
    /// A run starts.
    @ObservationIgnored var onStart: @MainActor () -> Void = {}
    /// Opens the batch a run kept, as the reader of the row it was started from (`NavigationModel.openFiltered`).
    @ObservationIgnored var onResult: @MainActor (TopicSummary, ReaderPostFilter) -> Void = { _, _ in }
    /// Whether the row's reader on screen is in the filter mode: opening it reads nothing on HFR, so the row stays unread.
    @ObservationIgnored var isShowing: @MainActor (TopicSummary.ID) -> Bool = { _ in false }
    /// The row was tapped: a reader in the filter mode gives way to the topic itself.
    @ObservationIgnored var onRowTap: @MainActor (TopicSummary) -> Void = { _ in }

    /// Clears the information by itself after `ConfirmationAutoDismiss.delay`, and never under VoiceOver (#1152, #864).
    let statusTimer = ConfirmationAutoDismiss()
    /// Speaks the information when it appears (VoiceOver); replaceable in tests.
    @ObservationIgnored var announce: @MainActor (String) -> Void = { ReaderAccessibility.announce($0) }

    private let services: FilteredPostsServices
    private var task: Task<Void, Never>?
    /// The latest run's task, kept after it ends or is cancelled so a test can wait for a stale run (test seam).
    private(set) var lastRun: Task<Void, Never>?
    private var generation = 0

    /// Creates a model over `services`.
    init(services: FilteredPostsServices = .unavailable) {
        self.services = services
    }

    /// Legacy's "N post(s)".
    nonisolated static func countText(_ count: Int) -> String {
        count <= 1 ? "\(count) post" : "\(count) posts"
    }

    /// Legacy's progress line: "N posts | page X/Y" (`FavoritePostFilterService.swift:10-19`).
    nonisolated static func statusText(_ progress: FilteredPostsProgress) -> String {
        "\(countText(progress.resultCount)) | page \(progress.page)/\(max(progress.maxPage, 1))"
    }

    /// The line the progress banner shows.
    var bannerText: String? {
        if let statusMessage { return statusMessage }
        return progress.map(Self.statusText)
    }

    // MARK: - First run

    /// Filters the topic `topic` from where the user stopped reading: the row's resume page and message (legacy
    /// `topic.curTopicPage` and the `#t<id>` of the favourite link, `FilterPostsQuotes.m:219-243`). Ignored while a run is
    /// going.
    func start(opening topic: TopicSummary) {
        if !isRunning, onReopen(topic) { return }
        guard let target = ReaderTarget(opening: topic), let id = topic.topicID ?? Self.topicID(of: target) else {
            errorMessage = Self.message(for: .invalidTopic)
            return
        }
        // A `numreponse` link names no page (issue #106): the row's own page is the best start.
        let page = target.numreponse == nil ? target.page : max(topic.currentPage ?? 1, 1)
        start(
            topic: id, title: topic.displayTitle, page: page, after: target.anchor ?? target.numreponse, knownMaxPage: topic.pageCount,
            row: topic
        )
    }

    /// Filters `topic` from `page`, skipping the messages up to `message` on that page. `row` is the list's row, nil without one.
    func start(
        topic: TopicID, title: String, page: Int, after message: Int?, knownMaxPage: Int? = nil, row: TopicSummary? = nil
    ) {
        guard !isRunning else { return }
        onStart()
        clearStatus()
        errorMessage = nil
        self.title = title
        isRunning = true
        progress = FilteredPostsProgress(page: max(page, 1), maxPage: max(knownMaxPage ?? page, page, 1), resultCount: 0)
        run { [self] id in
            let outcome = await services.read(topic: topic, title: title, page: page, after: message) { [weak self] progress in
                await self?.report(progress, run: id)
            }
            guard id == generation else { return }
            isRunning = false
            progress = nil
            switch outcome {
            case .success(let batch):
                guard let batch else { return }
                if batch.page.messages.isEmpty {
                    show(status: "Aucun post n'a été trouvé")
                } else {
                    let opened = row ?? TopicSummary(topicID: topic, title: title, path: "", pageCount: batch.maxPage)
                    onResult(opened, ReaderPostFilter(result: batch, services: services))
                }
            case .failure(let error):
                errorMessage = Self.message(for: error)
            }
        }
    }

    // MARK: - Control

    /// Stops the run in flight, which leaves nothing on screen.
    func cancel() {
        task?.cancel()
        task = nil
        generation += 1
        isRunning = false
        progress = nil
    }

    /// Says that a batch is ready and does not open by itself (`NavigationModel.openHeldBatch`).
    func sayBatchWaits() { show(status: Self.batchWaits) }

    /// The words of a batch that waits for the member.
    static let batchWaits = "Posts filtrés prêts. Pour les ouvrir : « Filtrer les posts »."

    /// The information is a result HFR gave: say it, and let it go by itself unless VoiceOver runs; the cross is the other way.
    private func show(status: String) {
        statusMessage = status
        announce(status)
        statusTimer.arm { [weak self] in self?.clearStatus() }
    }

    private func clearStatus() {
        statusMessage = nil
        statusTimer.cancel()
    }

    /// Hides the information line.
    func dismissStatus() {
        clearStatus()
    }

    /// Hides the failure alert.
    func dismissError() {
        errorMessage = nil
    }

    // MARK: - Reading

    private func run(_ body: @escaping @MainActor (Int) async -> Void) {
        task?.cancel()
        generation += 1
        let mine = generation
        let run = Task { await body(mine) }
        task = run
        lastRun = run
    }

    private func report(_ progress: FilteredPostsProgress, run id: Int) {
        // A stale run's report is dropped.
        guard id == generation, isRunning else { return }
        self.progress = progress
    }

    /// The batch as a reader page: every kept message normalized like the reader's (ADR 0006), in page order.
    @concurrent static func result(
        of batch: FilteredPostsBatch, topic: TopicID, title: String, normalizer: any MessageContentNormalizing
    ) async throws(FilteredPostsError) -> FilteredPostsResult {
        let base = HFRURL.base
        var messages: [ReaderMessage] = []
        messages.reserveCapacity(batch.posts.count)
        for post in batch.posts {
            // A cancelled run stops sanitizing; `read` turns this into "nothing to show".
            if Task.isCancelled { throw .network(.cancelled) }
            let block = post.block
            let content: MessageContent
            do throws(ParsingError) {
                content = try normalizer.normalize(contentHTML: block.contentHTML, pageURL: base)
            } catch {
                throw .page(error)
            }
            messages.append(ReaderMessage(
                numreponse: block.numreponse, author: block.author, isDeleted: block.isDeleted, isContinuation: false,
                avatarURL: block.avatarURL, dateText: block.dateText, editNote: block.editNote,
                quotedByCount: block.quotedByCount, content: content, quotes: ReaderMessage.quotes(of: content),
                actions: post.actions, servedAt: post.servedAt,
                unfilteredLink: FilteredPostsResult.permalink(of: block.numreponse, page: post.page, in: topic)
                    .map { UnfilteredPostLink(url: $0, page: post.page) }
            ))
        }
        let page = ReaderPage(
            topicID: topic, title: title, currentPage: max(batch.endPage, 1), maxPage: max(batch.maxPage, batch.endPage, 1),
            messages: messages
        )
        return FilteredPostsResult(
            topic: topic, page: page, startPage: batch.startPage, endPage: batch.endPage, maxPage: page.maxPage,
            isFinished: batch.isFinished
        )
    }

    private static func topicID(of target: ReaderTarget) -> TopicID? {
        if case .topic(let id) = target.source { return id }
        return nil
    }

    /// French text of a failure (legacy alert "Filtre impossible").
    nonisolated static func message(for error: FilteredPostsError) -> String {
        switch error {
        case .invalidTopic: "Ce sujet ne peut pas être filtré."
        case .network(.offline): "Pas de connexion. Réessayez une fois connecté."
        case .network(.timedOut): "Le forum n'a pas répondu à temps."
        case .network(.httpStatus(let code, _)): "Le forum a répondu avec une erreur (\(code))."
        case .network: "Une page n'a pas pu être lue."
        case .unexpectedPage, .page: "Une page du sujet est illisible."
        }
    }
}
