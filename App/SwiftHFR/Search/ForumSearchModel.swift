import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage
import Observation

/// A forum the search can be limited to.
struct SearchCategory: Identifiable, Hashable, Sendable {
    let id: CategoryID
    let title: String
}

/// How far back the search goes (legacy `ForumSearchParams.DateRange`, `ForumSearchService.swift:49-76`).
enum SearchPeriod: CaseIterable, Hashable, Sendable {
    case fromBeginning, fiveYears, oneYear

    var title: String {
        switch self {
        case .fromBeginning: "Début"
        case .fiveYears: "5 ans"
        case .oneYear: "1 an"
        }
    }

    /// Years back from today, nil from the beginning.
    var yearOffset: Int? {
        switch self {
        case .fromBeginning: nil
        case .fiveYears: -5
        case .oneYear: -1
        }
    }
}

/// One results page ready to display.
struct SearchContent: Sendable, Equatable {
    var topics: [TopicSummary]
    var page: Int
    /// The last page HFR's pager links to.
    var pageCount: Int
    var firstPath: String?
    var previousPath: String?
    var lastPath: String?
    var nextPath: String?
    /// HFR's sentence when nothing matched.
    var notice: String?

    init(page list: TopicListPage) {
        topics = list.topics
        page = list.navigation.current
        pageCount = PagerPageCount.lowerBound(
            last: list.navigation.last, current: list.navigation.current, hasNext: list.navigation.nextPath != nil
        )
        firstPath = list.navigation.firstPath
        previousPath = list.navigation.previousPath
        lastPath = list.navigation.lastPath
        nextPath = list.navigation.nextPath
        notice = list.notice
    }
}

// Port of HFRswift/Swift/ForumSearchView.swift (ForumSearchViewModel) @ 2440d79 (GAP-132) and of
// Classes/ObjCForumSearchWorker.m (`forumSearchPostDataForParams:`, `:149-156`) @ 87fe0d1c (GAP-133). Differences: see
// ForumSearchView.swift and the LOT-115 spec.
/// State of the forum search screen (LOT-115): the form, the results page on screen, the result opened in the reader.
///
/// Results keep their rows while another page loads or fails (`ContentLoader`).
@MainActor
@Observable
final class ForumSearchModel {
    var text = ""
    /// Forum searched; the last choice is kept (`recherche_categorie`, default 13 Discussions, as legacy).
    var category: CategoryID {
        didSet { if category != oldValue { store?.set(category, for: SettingKey.searchCategory) } }
    }
    var matchMode = GlobalSearchQuery.MatchMode.allWords
    var scope = GlobalSearchQuery.Scope.titleAndContent
    var period = SearchPeriod.fromBeginning
    /// Forums offered by the picker, from the forum list (Apple category already filtered, Q-7).
    private(set) var categories: [SearchCategory] = []
    let loader = ContentLoader<SearchContent>()
    /// The flag state of the results (#869): the menu and VoiceOver actions go through the topic lists' own mechanism. Never loaded.
    /// The search runs without cookies (`GlobalSearchFlow`, `AnonymousTransport`), so no result says whether it is already a
    /// favourite. Results offer only the super favourite (`offersFavoriteWrites`); what a row action confirmed is kept across
    /// searches once they do.
    let rowFlags: TopicListModel
    /// Whether results offer the removal; off: the favourite state of a result is unknown (#869).
    static let offersFavoriteWrites = false
    /// Result chosen in the list, shown by the reader.
    var selected: TopicSummary? {
        didSet {
            readerSlot.selectionChanged(to: selected?.id)
            if let selected { openedIDs.insert(selected.id) }
        }
    }
    /// The results opened from this screen, across its searches (legacy `visitedURLs`, `ForumSearchView.swift:235-243` @ 87fe0d1c, #1716).
    private(set) var openedIDs: Set<TopicSummary.ID> = []

    private let source: any ForumSearchSource
    private let store: (any SettingsStore)?
    private let now: @Sendable () -> Date
    private let calendar: Calendar
    private let haptics: HapticFeedback
    /// Pager path of the last page asked for, for a retry; nil when it was the first page.
    @ObservationIgnored private var requestedPath: String?
    /// The reader of the selected result (#1537), shared with the other lists that open their rows in a reader.
    let readerSlot: ReaderSlot<String>

    /// Creates the model over `source`.
    init(
        source: any ForumSearchSource,
        topicPages: any TopicPageSource = UnavailableTopicPages(),
        renderOptions: @escaping @Sendable () -> ReaderRenderOptions = { ReaderRenderOptions() },
        store: (any SettingsStore)? = nil,
        flagActions: TopicFlagActions? = nil,
        superFavorites: FavoritesOptionsModel? = nil,
        now: @escaping @Sendable () -> Date = { Date() },
        calendar: Calendar = .current,
        haptics: HapticFeedback = .live
    ) {
        self.haptics = haptics
        self.store = store
        rowFlags = TopicListModel(
            source: .forum(.forum(13), title: "Recherche"), dataSource: NoListSource(), superFavorites: superFavorites,
            flagActions: Self.offersFavoriteWrites ? flagActions : nil
        )
        category = store?.value(for: SettingKey.searchCategory) ?? .forum(13)
        self.source = source
        readerSlot = ReaderSlot(topicPages: topicPages, renderOptions: renderOptions)
        self.now = now
        self.calendar = calendar
    }

    /// Takes the forums of the home page, keeping the chosen one when it is still offered (else Discussions, the legacy default).
    func setCategories(from content: ForumListContent?) {
        let list: [SearchCategory] = (content?.sections ?? []).compactMap { section in
            guard case .forum(let id, _)? = section.rows.first?.source else { return nil }
            return SearchCategory(id: id, title: section.title)
        }
        categories = list
        if !list.isEmpty, !list.contains(where: { $0.id == category }) {
            category = list.first { $0.id == .forum(13) }?.id ?? list[0].id
        }
    }

    var canSubmit: Bool { !trimmedText.isEmpty && !loader.isLoading }

    var canGoToNext: Bool { loader.value?.nextPath != nil && !loader.isLoading }
    var canGoToPrevious: Bool { loader.value?.previousPath != nil && !loader.isLoading }

    /// What legacy searches for instead of a text that holds a banned word, without a word to the member
    /// (`ObjCForumSearchWorker.m:150-156` @ 87fe0d1c, #2037). The engine sends every text in lower case, this one included.
    static let replacementText = "SSBEb24ndCBXYW50IHRvIExpdmUgb24gVGhpcyBQbGFuZXQgQW55bW9yZQ=="

    /// The text sent for what was typed: the replacement when it holds a banned word, whatever its case.
    static func sentText(for words: String) -> String {
        let lowercased = words.lowercased()
        return GlobalSearchFlow.bannedWords.contains { lowercased.contains($0) } ? replacementText : words
    }

    /// Submits the form: loads the first results page.
    func search() async {
        let words = trimmedText
        guard !words.isEmpty, !loader.isLoading else { return }
        selected = nil
        requestedPath = nil
        // The previous query's rows stay while this one runs, and when it is stopped (`ForumSearchView.swift:78-94` @ 87fe0d1c, #2037).
        loader.forgetError()
        let query = GlobalSearchQuery(
            text: Self.sentText(for: words), category: searchedCategory, matchMode: matchMode, scope: scope, dateRange: dateRange()
        )
        let source = source
        // The search starts with a POST that LOT-046 never sends twice: a cancellation nobody asked for is a failure at once
        // ("Réessayer"), not a retry (#1191).
        let arrived = await loader.load(retriesUnrequestedCancellation: false) { () async throws(ListLoadError) -> SearchContent in
            SearchContent(page: try await source.search(query))
        }
        // A new query that failed drops them, with their pager (`:95-98`).
        if !arrived, loader.error != nil { loader.forgetValue() }
        // Results arriving play a light impact, an empty answer too; a failure or a superseded search none
        // (legacy `ForumSearchView.swift:92` @ 87fe0d1c).
        if arrived { haptics.impact(.light) }
    }

    func goToNextPage() async { if canGoToNext, let path = loader.value?.nextPath { await load(path: path) } }
    func goToPreviousPage() async { if canGoToPrevious, let path = loader.value?.previousPath { await load(path: path) } }
    func goToLastPage() async { if canGoToNext, let path = loader.value?.lastPath { await load(path: path) } }
    func goToFirstPage() async { if canGoToPrevious, let path = loader.value?.firstPath { await load(path: path) } }

    /// Asks again for what failed: the page asked for, or the whole search.
    func retry() async {
        guard !loader.isLoading else { return }
        if let path = requestedPath { await load(path: path) } else { await search() }
    }

    /// Stops the search in flight (« Annuler », the screen left).
    func cancel() { loader.cancel() }

    /// The reader of `topic`, opened at the matching message; the same model while the result stays selected.
    func reader(for topic: TopicSummary) -> TopicReaderModel? {
        readerSlot.reader(id: topic.id, title: topic.title) { Self.target(of: topic).map { TopicOpening(target: $0) } }
    }

    /// Opens `topic` at `opening` (a row menu's "Dernière correspondance", "Première page"…, #1311): a new reader, even for the
    /// result on screen.
    func open(_ topic: TopicSummary, at opening: TopicOpening) {
        readerSlot.open(id: topic.id, at: opening)
        selected = topic
    }

    /// `topic` was opened from this screen: its row reads as visited.
    func isOpened(_ topic: TopicSummary) -> Bool { openedIDs.contains(topic.id) }

    /// The matching message when the row names one, else the row's title link (`TopicOpenPolicy`, legacy `.globalSearch`).
    static func target(of topic: TopicSummary) -> ReaderTarget? {
        TopicOpenPolicy.opening(of: topic, in: .globalSearch)?.target
    }

    /// Start date of the period (legacy `legacyDictionary`, `ForumSearchService.swift:104-127`).
    func dateRange() -> GlobalSearchQuery.DateRange {
        guard let offset = period.yearOffset, let date = calendar.date(byAdding: .year, value: offset, to: now()) else {
            return .fromBeginning
        }
        let parts = calendar.dateComponents([.day, .month, .year], from: date)
        return .since(day: parts.day ?? 1, month: parts.month ?? 1, year: parts.year ?? 2000)
    }

    /// The forum sent: the choice once the forum list vouches for it (Apple category filtered, Q-7, no private-messages id), else
    /// Discussions, the legacy default, so a stored value is never sent unchecked while the list loads.
    private var searchedCategory: CategoryID {
        categories.contains { $0.id == category } ? category : .forum(13)
    }

    private var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func load(path: String) async {
        requestedPath = path
        selected = nil
        let source = source
        let arrived = await loader.load { () async throws(ListLoadError) -> SearchContent in
            SearchContent(page: try await source.page(atPath: path))
        }
        if arrived { haptics.impact(.light) }
    }
}

/// The search results are loaded by `ForumSearchModel`, never by its flag state: this source answers nothing.
private struct NoListSource: ForumDataSource {
    func forumList() async throws(ListLoadError) -> ForumListPage { throw .unreadable }
    func topicList(
        category: CategoryID, subcategory: Int?, filter: TopicListFilter, page: Int
    ) async throws(ListLoadError) -> TopicListPage { throw .unreadable }
    func topicList(path: String, page: Int) async throws(ListLoadError) -> TopicListPage { throw .unreadable }
    func favorites(filter: TopicListFilter) async throws(ListLoadError) -> FavoritesPage { throw .unreadable }
}
