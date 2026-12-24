import HFRModels
import Observation

/// Selection and per-screen models of the three-column navigation: forums, topics, messages.
@MainActor
@Observable
final class NavigationModel {
    let forums: ForumListModel
    /// Forum, flags or favourites chosen in the sidebar.
    var selectedSource: TopicSource? {
        didSet {
            guard selectedSource != oldValue else { return }
            leaveHeldBatch()
            // Another source starts from a fresh reader: a cached one could still hold a followed link's reader (CodeRabbit, #389).
            selectedTopic = nil
            readerSlot.reset()
            // Picking the flags or the favourites is the favourites mode (`vos_sujets`), so it is what the tab opens on next time.
            if let mode = selectedSource?.favoritesMode { favorites?.mode = mode }
        }
    }
    /// Options of the favourites lists (LOT-124); nil on the Catégories tab.
    let favorites: FavoritesOptionsModel?
    /// The account's super-favourites for every list's menu and VoiceOver actions (#869, #1691), the Catégories tab included;
    /// `favorites` when nil.
    let superFavorites: FavoritesOptionsModel?
    /// The Tous / Favoris / Suivis / Lus choice of the category lists; nil where the tab has none (Favoris).
    let topicFilter: TopicFilterModel?
    /// Favoris: the category a section title pushed on the favourites list (legacy pushed `ForumTopicsListView` in the Favoris
    /// stack); the selection stays on the favourites.
    var openedCategory: TopicSource?
    /// Topic chosen in the middle column, shown by the reader in the detail column. Another topic, or none, drops the reader:
    /// the topic reopens fresh, not under a page its links had pushed (#512, #1089).
    var selectedTopic: TopicSummary? {
        didSet {
            // Decided now, before the list marks the row opened: « Favoris uniquement » reads that mark (`TopicOpenPolicy`, #1715). A
            // second write of the same tap (`reselectOnTap`) does not decide again.
            if selectedTopic?.id != oldValue?.id {
                selectedOpening = selectedTopic.flatMap { defaultOpening(of: $0) }
                // Another topic was chosen instead of the batch that waits; none (back to the list) lets it open.
                if selectedTopic != nil { leaveHeldBatch() }
            }
            selectionCount += 1
            readerSlot.selectionChanged(to: selectedTopic?.id)
        }
    }
    /// Where the row of `selectedTopic` opens, as it was when the row was chosen.
    @ObservationIgnored private var selectedOpening: TopicOpening?
    /// How many times a topic was chosen, the one already open included: `didSet` runs on a write of an equal value, which
    /// `selectedTopic` itself cannot tell. The Duo's portrait split closes its list column on each (legacy `selectTopic`,
    /// `MainWindow.swift:2213-2217` @ 87fe0d1c, #1852).
    private(set) var selectionCount = 0
    /// The post filter's first run (LOT-114), started from a favourite; one per navigation, so it survives a change of column. Its batch
    /// opens as the row's reader (`openFiltered`, #2031).
    let filtering: FilteredPostsModel

    /// The batch of a run that ended while something was being written in the column's readers (`openFiltered`).
    @ObservationIgnored private var heldBatch: HeldBatch?
    /// How long what held the batch must be over before it opens: a sheet that closes may lead to another (the profile to its MP, a
    /// question to its answer). Tests set zero.
    @ObservationIgnored var heldBatchDelay = Duration.milliseconds(500)

    private let dataSource: any ForumDataSource
    /// The flag writes the lists offer (LOT-125); nil when logged out.
    let flagActions: TopicFlagActions?
    /// The reader of the selected topic (#1537), shared with the other lists that open their rows in a reader.
    let readerSlot: ReaderSlot<String>
    private let sessionIsLoggedIn: @Sendable () async -> Bool
    /// A cache, not display state: `topicList(for:)` is called from a view body and must not invalidate it.
    @ObservationIgnored private var topicLists: [TopicSource: TopicListModel] = [:]

    /// Creates the navigation over `dataSource`.
    init(
        dataSource: any ForumDataSource,
        forums: ForumListModel? = nil,
        sessionIsLoggedIn: @escaping @Sendable () async -> Bool = { false },
        topicPages: any TopicPageSource = UnavailableTopicPages(),
        renderOptions: @escaping @Sendable () -> ReaderRenderOptions = { ReaderRenderOptions() },
        filteredPosts: FilteredPostsServices = .unavailable,
        startupSource: TopicSource? = nil,
        favorites: FavoritesOptionsModel? = nil,
        superFavorites: FavoritesOptionsModel? = nil,
        flagActions: TopicFlagActions? = nil,
        topicFilter: TopicFilterModel? = nil
    ) {
        self.favorites = favorites
        self.superFavorites = superFavorites ?? favorites
        self.topicFilter = topicFilter
        self.flagActions = flagActions
        filtering = FilteredPostsModel(services: filteredPosts)
        self.dataSource = dataSource
        readerSlot = ReaderSlot(topicPages: topicPages, renderOptions: renderOptions)
        self.sessionIsLoggedIn = sessionIsLoggedIn
        self.forums = forums ?? ForumListModel(dataSource: dataSource)
        // `didSet` does not run in `init`; no topic is chosen yet anyway.
        selectedSource = startupSource
        filtering.onStart = { [weak self] in
            // One batch at a time: the new run replaces the one that waits.
            self?.heldBatch = nil
            self?.readerSlot.model?.forgetWriteOutcomes()
        }
        filtering.onReopen = { [weak self] topic in self?.reopenHeldBatch(of: topic) ?? false }
        filtering.onResult = { [weak self] topic, filter in self?.openFiltered(topic, filter) }
        filtering.isShowing = { [weak self] id in self?.readerSlot.showsFilter(id: id) ?? false }
        filtering.onRowTap = { [weak self] topic in self?.leaveFilter(of: topic) }
    }

    /// Whether the account is signed in: what the last forum list says, else what the session says (a list opened before the
    /// home page loaded must not call a plain HFR notice a login wall; a home page read before a re-login in place no longer
    /// answers, #1195).
    func isLoggedIn() async -> Bool {
        if let known = forums.loginStatePage?.isLoggedIn { return known }
        return await sessionIsLoggedIn()
    }

    /// The session changed in place (#1195): every topic list loaded so far depends on whether the account was signed in
    /// (its filter, its notices). The lists this navigation shows (the selection, a category pushed from Favoris) reload now;
    /// the others when they are shown again.
    func sessionDidChange() async {
        let shown = Set([selectedSource, openedCategory].compactMap { $0 })
        for list in topicLists.values { list.sessionDidChange() }
        for source in shown {
            await topicLists[source]?.reloadAfterSessionChange()
        }
    }

    /// The session expired under a home page that already says logged out (a launch with an expired session, #1235): a list
    /// whose load started before that page landed took the session's own cookie-based answer and says signed in, with the
    /// filter offered and a login wall shown as a plain notice. Those lists reload (the ones on screen now, the others when shown
    /// again); a list that already says logged out sends nothing.
    func sessionDidExpireUnderLoggedOutHome() async {
        // A list still loading has no page yet but took the session's answer: it lands signed in, so it counts too.
        let signedIn = topicLists.filter { $0.value.isSignedIn || $0.value.isLoadingPage }
        for list in signedIn.values { list.sessionDidChange() }
        for source in Set([selectedSource, openedCategory].compactMap { $0 }) {
            await signedIn[source]?.reloadAfterSessionChange()
        }
    }

    /// Reloads the list the selection shows, as a re-selection of its tab does (#426); true when the list took a new page (#1790).
    @discardableResult
    func reloadSelectedTopicList() async -> Bool {
        guard let source = selectedSource else { return false }
        let list = topicList(for: source)
        return await list.loader.didUpdate { await list.refresh() }
    }

    /// The model of `source`, created once so going back keeps rows, page and scroll position.
    func topicList(for source: TopicSource) -> TopicListModel {
        if let existing = topicLists[source] { return existing }
        let model = TopicListModel(
            source: source, dataSource: dataSource, isLoggedIn: { [weak self] in await self?.isLoggedIn() ?? false },
            favorites: favorites, superFavorites: superFavorites, flagActions: flagActions, topicFilter: topicFilter
        )
        topicLists[source] = model
        return model
    }

    /// Opens `category` from a Favoris heading on the Favoris filter, whatever the favourites mode (legacy `initialFlagOverride:
    /// .favorites`, `Favorites.swift:357` @ 87fe0d1c, which also wrote the global choice: so does this). Pushed on the Favoris
    /// stack; regular-width iPad switches to Catégories instead (`RootModel.showCategoryFromFavorites`).
    func openCategory(_ category: TopicSource) {
        topicFilter?.flag = .favorites
        openedCategory = category
    }

    /// The sub-forum menu and filter of the forum list `source`; nil for flags and favourites, or where the tab has no filter.
    func scope(for source: TopicSource) -> ForumScope? {
        guard let topicFilter, source.isForumList else { return nil }
        return ForumScope(
            section: { [forums] in forums.loader.value?.section(containing: source) }, filter: topicFilter,
            select: { [weak self] in
                // In Favoris the category was pushed, so a sub-forum replaces it there; in Catégories it is the selection.
                if self?.favorites != nil { self?.openedCategory = $0 } else { self?.selectedSource = $0 }
            }
        )
    }

    /// The reader of `topic`: the same model while the topic stays selected, a new one (a new load) for another topic.
    /// Nil when the row names no topic page. The default opening is legacy's rule for the list the row is in (`TopicOpenPolicy`).
    func reader(for topic: TopicSummary) -> TopicReaderModel? {
        readerSlot.reader(id: topic.id, title: topic.title, default: {
            topic.id == selectedTopic?.id ? selectedOpening : defaultOpening(of: topic)
        })
    }

    /// Where a tap on `topic` opens it now, from the list on screen (a category pushed from Favoris covers the favourites).
    private func defaultOpening(of topic: TopicSummary) -> TopicOpening? {
        let source = openedCategory ?? selectedSource
        let list = source.flatMap { topicLists[$0] }
        var topic = topic
        // A flag HFR confirmed removed no longer names a page (legacy empties `aURLOfFlag`, `MainWindow.swift:123` @ 87fe0d1c).
        if list?.confirmedFlagChange(topic) == .flagRemoved { topic.flagPath = nil }
        let context: TopicOpenPolicy.Context = switch source {
        case .flagged: .flagsAndFavorites
        case .favorites: .favoritesOnly(isMarkedRead: list?.isMarkedRead(topic) ?? false)
        case .forum, .subforum, nil: .forum(filter: list?.loadedFilter ?? .all)
        }
        return TopicOpenPolicy.opening(of: topic, in: context)
    }

    /// Whether the detail column shows a reader for the selected topic: one is chosen and its row names a topic page.
    /// `selectedTopic` alone is not that, as `reader(for:)` is nil for a row with no usable link, where the column shows
    /// `MessagePlaceholderView` (#1872).
    var selectedHasReader: Bool {
        guard let selectedTopic else { return false }
        return readerSlot.hasReader(id: selectedTopic.id, default: { selectedOpening })
    }

    /// Closes the readers the selected topic's links opened, keeping that topic's reader and its page: a fold or an unfold of the
    /// iPhone Duo carries the root reader only (`RootModel.rootSwapped`).
    func closeLinkedReaders() {
        readerSlot.closeLinkedReaders()
    }

    /// Opens the batch `filter` holds as the reader of `topic`: in the detail column, or pushed over the list where the split is
    /// collapsed, as a row's tap (legacy `onSelectTopic` and `navigateToFavoritePostFilter`, `Favorites.swift:1012-1036, 879-898`
    /// @ 87fe0d1c, #2031). While a composer or another sheet is open over a reader of the column, or a write is on its way or left to
    /// check, the batch waits: opening it would destroy that reader with what is typed.
    private func openFiltered(_ topic: TopicSummary, _ filter: ReaderPostFilter) {
        heldBatch = HeldBatch(topic: topic, filter: filter)
        openHeldBatch()
    }

    /// Opens the batch that waits once nothing holds the column, and says there how the write it waited for ended. Called again at each
    /// change of what holds it.
    private func openHeldBatch() {
        guard let held = heldBatch, !held.isLeft else { return }
        let waits = withObservationTracking {
            selectedTopic != nil && readerSlot.model?.holdsColumn == true
        } onChange: { [weak self] in
            // After the change: `onChange` runs before it.
            Task { @MainActor [weak self] in await self?.openHeldBatchAfterDelay() }
        }
        guard !waits else {
            heldBatch?.waited = true
            // Two columns have no way back to the list: what the member does next opens it, so it is said.
            if readerSlot.model?.hasWriteToCheck == true { sayHeldBatchWaits() }
            return
        }
        heldBatch = nil
        filtering.dismissStatus()
        // What the reader it replaces was saying: HFR's sentence, or the end of an alert, an AQ, a bookmark, a private message.
        let last = held.waited ? readerSlot.model?.onScreen : nil
        let (outcome, notice) = (last?.writeOutcome, last?.menuFeedbackState.toast)
        readerSlot.open(id: held.topic.id, title: held.topic.title, filter: held.filter)
        selectedTopic = held.topic
        if let outcome { readerSlot.model?.show(outcome) }
        if let notice { readerSlot.model?.showToast(notice) }
    }

    private func openHeldBatchAfterDelay() async {
        if heldBatchDelay > .zero { try? await Task.sleep(for: heldBatchDelay) }
        openHeldBatch()
    }

    /// Something else was opened while the batch waited: it stays, no longer opens by itself, and the list says how to open it.
    private func leaveHeldBatch() {
        guard heldBatch != nil else { return }
        heldBatch?.isLeft = true
        heldBatch?.isSaid = false
        sayHeldBatchWaits()
    }

    /// Once for each reason to say it.
    private func sayHeldBatchWaits() {
        guard heldBatch?.isSaid == false else { return }
        heldBatch?.isSaid = true
        filtering.sayBatchWaits()
    }

    /// « Filtrer les posts » on the row whose batch waits opens it, with no page read again; false when it has none.
    private func reopenHeldBatch(of topic: TopicSummary) -> Bool {
        guard heldBatch?.topic.id == topic.id else { return false }
        heldBatch?.isLeft = false
        readerSlot.model?.forgetWriteOutcomes()
        openHeldBatch()
        return true
    }

    /// A tap on the row whose filtered posts are on screen opens the topic itself: the selection does not change, so the tap says it.
    private func leaveFilter(of topic: TopicSummary) {
        guard selectedTopic?.id == topic.id, readerSlot.showsFilter(id: topic.id), let opening = defaultOpening(of: topic) else { return }
        (openedCategory ?? selectedSource).flatMap { topicLists[$0] }?.markOpened(topic)
        open(topic, at: opening)
    }

    /// Stops every filter run of this navigation: a new session replaces it.
    func cancelFiltering() {
        heldBatch = nil
        filtering.cancel()
        readerSlot.cancelFilter()
    }

    /// Opens `topic` at `opening` (a row menu's "Première page", "Dernière page"…, LOT-125): a new reader, even for the topic
    /// on screen.
    func open(_ topic: TopicSummary, at opening: TopicOpening) {
        leaveHeldBatch()
        readerSlot.open(id: topic.id, at: opening)
        selectedTopic = topic
    }
}

/// A filter's batch that waits for its place, with the row it was started from.
private struct HeldBatch {
    let topic: TopicSummary
    let filter: ReaderPostFilter
    /// It did wait: what it waited for has an end to tell.
    var waited = false
    /// The member opened something else meanwhile: it opens only when asked.
    var isLeft = false
    /// The list said that it waits.
    var isSaid = false
}

/// A topic page source that has no forum behind it (previews and tests that never open a topic).
struct UnavailableTopicPages: TopicPageSource {
    func page(for target: ReaderTarget) async throws(ListLoadError) -> ReaderPage { throw .other }
}
