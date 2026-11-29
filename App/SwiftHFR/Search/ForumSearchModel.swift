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
    var firstPath: String?
    var previousPath: String?
    var lastPath: String?
    var nextPath: String?
    /// HFR's sentence when nothing matched.
    var notice: String?

    init(page list: TopicListPage) {
        topics = list.topics
        page = list.navigation.current
        firstPath = list.navigation.firstPath
        previousPath = list.navigation.previousPath
        lastPath = list.navigation.lastPath
        nextPath = list.navigation.nextPath
        notice = list.notice
    }
}

// Port of HFRswift/Swift/ForumSearchView.swift (ForumSearchViewModel) @ 2440d79 (GAP-132, GAP-133). Differences: see
// ForumSearchView.swift and the LOT-115 spec.
/// State of the forum search screen (LOT-115): the form, the results page on screen, the result opened in the reader.
///
/// A banned word (Q-7) is refused here, before any request, with a warning. Results keep their rows while another page
/// loads or fails (`ContentLoader`).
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
    /// The banned word the last submit was refused for; cleared by the next accepted search.
    private(set) var bannedWord: String?
    let loader = ContentLoader<SearchContent>()
    /// The flag state of the results (#869): the swipes go through the topic lists' own mechanism. This model is never loaded.
    /// The search runs without cookies (`GlobalSearchFlow`, `AnonymousTransport`), so no result says whether it is already a
    /// favourite: adding one could move an existing favourite to the last message. Until the operator decides, results offer
    /// only the super favourite (`offersFavoriteWrites`); what a swipe confirmed is kept across searches once they do.
    let rowFlags: TopicListModel
    /// Whether results offer « Ajouter aux favoris » and the removal; off: the favourite state of a result is unknown (#869).
    static let offersFavoriteWrites = false
    /// Result chosen in the list, shown by the reader.
    var selected: TopicSummary? {
        didSet { if selected == nil { currentReader = nil } }
    }

    private let source: any ForumSearchSource
    private let store: (any SettingsStore)?
    private let topicPages: any TopicPageSource
    private let renderOptions: @Sendable () -> ReaderRenderOptions
    private let now: @Sendable () -> Date
    private let calendar: Calendar
    private let haptics: HapticFeedback
    /// Pager path of the last page asked for, for a retry; nil when it was the first page.
    @ObservationIgnored private var requestedPath: String?
    @ObservationIgnored private var currentReader: (id: String, model: TopicReaderModel)?
    /// A row menu's opening, taken by the next `reader(for:)` of that result (#1311).
    @ObservationIgnored private var requestedOpening: (id: String, opening: TopicOpening)?
    /// Bumped by every `open(_:at:)`, so the reader's view is rebuilt even when the result stays selected.
    private(set) var readerGeneration = 0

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
        self.topicPages = topicPages
        self.renderOptions = renderOptions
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

    /// Words of 1 to 3 letters: HFR may not index them (HFR-PROTOCOL §7b B3, unsettled), so the form only hints.
    var hasShortWord: Bool {
        trimmedText.split(whereSeparator: \.isWhitespace).contains { $0.count < 4 }
    }

    var canGoToNext: Bool { loader.value?.nextPath != nil && !loader.isLoading }
    var canGoToPrevious: Bool { loader.value?.previousPath != nil && !loader.isLoading }

    /// Submits the form: refuses a banned word without sending anything, else loads the first results page.
    func search() async {
        let words = trimmedText
        guard !words.isEmpty, !loader.isLoading else { return }
        if let word = GlobalSearchFlow.bannedWords.first(where: { words.lowercased().contains($0) }) {
            bannedWord = word
            return
        }
        bannedWord = nil
        selected = nil
        requestedPath = nil
        // A new query drops the previous one's rows and pager, as legacy did on failure (`ForumSearchView.swift:95-98`).
        loader.reset()
        let query = GlobalSearchQuery(text: words, category: searchedCategory, matchMode: matchMode, scope: scope, dateRange: dateRange())
        let source = source
        // The search starts with a POST that LOT-046 never sends twice: a cancellation nobody asked for is a failure at once
        // ("Réessayer"), not a retry (#1191).
        let arrived = await loader.load(retriesUnrequestedCancellation: false) { () async throws(ListLoadError) -> SearchContent in
            SearchContent(page: try await source.search(query))
        }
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

    /// Stops the search in flight (the Annuler button).
    func cancel() { loader.cancel() }

    /// The reader of `topic`, opened at the matching message; the same model while the result stays selected.
    func reader(for topic: TopicSummary) -> TopicReaderModel? {
        if let currentReader, currentReader.id == topic.id { return currentReader.model }
        let requested = requestedOpening?.id == topic.id ? requestedOpening?.opening : nil
        requestedOpening = nil
        guard let target = requested?.target ?? Self.target(of: topic) else { return nil }
        let model = TopicReaderModel(
            target: target, title: topic.title, source: topicPages, opensAtLastMessage: requested?.atLastMessage ?? false,
            renderOptions: renderOptions
        )
        currentReader = (topic.id, model)
        return model
    }

    /// Opens `topic` at `opening` (a row menu's "Dernière correspondance", "Première page"…, #1311): a new reader, even for the
    /// result on screen.
    func open(_ topic: TopicSummary, at opening: TopicOpening) {
        requestedOpening = (topic.id, opening)
        // The pushed readers go with it: a stack that only changes identity keeps what a link pushed on top (#1089).
        currentReader?.model.closeLinkedReaders()
        currentReader = nil
        readerGeneration += 1
        selected = topic
    }

    /// The matching message when the row names one, else what a topic row opens.
    static func target(of topic: TopicSummary) -> ReaderTarget? {
        if let hit = topic.searchHit, let target = ReaderTarget(link: hit.postPath, fallbackTopic: topic.topicID) { return target }
        return ReaderTarget(opening: topic)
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
