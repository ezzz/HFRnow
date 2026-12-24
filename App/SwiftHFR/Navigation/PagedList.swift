import HFRModels

/// What a paged list has to say about its position and how it loads a page; the moves, their clamp and the pager are shared
/// (#1543). The topic lists and the Messages list conform.
@MainActor
protocol PagedList: AnyObject {
    /// Page on screen; 1 before the first load.
    var currentPage: Int { get }
    /// Pages in the list; a lower bound unless `pageCountIsExact`.
    var pageCount: Int { get }
    var pageCountIsExact: Bool { get }
    var hasNext: Bool { get }
    var isLoadingPage: Bool { get }
    /// False on a list that has one page by nature (flags, favourites): no step is offered.
    var isPaged: Bool { get }
    /// Loads HFR page `page`. `exact` asks for that page and nothing past it (a list that searches on when its page shows
    /// no row must not); the « next » arrow alone is not exact.
    func loadPage(_ page: Int, exact: Bool) async
}

extension PagedList {
    var isPaged: Bool { true }
    var canGoToPrevious: Bool { isPaged && currentPage > 1 && !isLoadingPage }
    var canGoToNext: Bool { isPaged && hasNext && !isLoadingPage }
    /// Offered only when `pageCount` is the real last page.
    var canGoToLast: Bool { canGoToNext && pageCountIsExact }

    func goToNextPage() async { if canGoToNext { await loadPage(currentPage + 1, exact: false) } }
    func goToPreviousPage() async { if canGoToPrevious { await loadPage(currentPage - 1, exact: true) } }
    func goToFirstPage() async { await goToPage(1) }
    func goToLastPage() async { if canGoToLast { await goToPage(pageCount) } }

    /// Exactly HFR page `page`; clamped to 1...`pageCount` unless that is only a lower bound.
    func goToPage(_ page: Int) async {
        guard isPaged, !isLoadingPage else { return }
        let target = pageCountIsExact ? min(max(page, 1), pageCount) : max(page, 1)
        if target != currentPage { await loadPage(target, exact: true) }
    }

    /// What the pager's page menu asks for (#968, #980): the steps are the arrows' own moves, « Première page »,
    /// « Dernière page » and a typed page are exactly that page.
    func perform(_ jump: PagerJump) async {
        switch jump {
        case .first: await goToFirstPage()
        case .previous: await goToPreviousPage()
        case .next: await goToNextPage()
        case .last: await goToLastPage()
        case .page(let page): await goToPage(page)
        }
    }

    /// The list's pager: legacy's glass row, first, ‹, « n / m » (opens the page picker), ›, last (#1953).
    var pager: PagerToolbar {
        PagerToolbar(
            first: .init(enabled: canGoToPrevious) { Task { await self.goToFirstPage() } },
            previous: .init(enabled: canGoToPrevious) { Task { await self.goToPreviousPage() } },
            next: .init(enabled: canGoToNext) { Task { await self.goToNextPage() } },
            last: .init(enabled: canGoToLast) { Task { await self.goToLastPage() } },
            status: .pageOf(currentPage, pageCount, isExact: pageCountIsExact),
            jump: { jump in Task { await self.perform(jump) } }, isLoading: isLoadingPage
        )
    }
}

/// HFR's pager is a window: its last page is a lower bound of the count.
enum PagerPageCount {
    /// At least `current`, and one more when a next page exists.
    static func lowerBound(last: Int, current: Int, hasNext: Bool) -> Int {
        max(last, current + (hasNext ? 1 : 0))
    }
}
