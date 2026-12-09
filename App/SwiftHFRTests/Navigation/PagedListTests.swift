@testable import SwiftHFR
import Testing

/// The paging rules both row lists share (#1543), pinned once on a fake conformer: the topic list and the Messages list keep
/// only what their own load adds (`TopicListPagerTests`, `MessageListModelTests` pin them on the real models).
@MainActor
struct PagedListTests {
    /// Records the loads the shared moves ask for.
    @MainActor
    private final class Fake: PagedList {
        var currentPage = 1
        var pageCount = 1
        var pageCountIsExact = true
        var hasNext = false
        var isLoadingPage = false
        var isPaged = true
        var loads: [String] = []

        func loadPage(_ page: Int, exact: Bool) async {
            loads.append("\(page)\(exact ? "!" : "")")
        }
    }

    private func fake(page: Int, of count: Int, exact: Bool = true) -> Fake {
        let list = Fake()
        list.currentPage = page
        list.pageCount = count
        list.pageCountIsExact = exact
        list.hasNext = page < count
        return list
    }

    @Test func theStepsAreOfferedByPositionAndNeverWhileLoading() {
        let list = fake(page: 3, of: 5)
        #expect(list.canGoToPrevious && list.canGoToNext && list.canGoToLast)
        list.isLoadingPage = true
        #expect(!list.canGoToPrevious && !list.canGoToNext && !list.canGoToLast)
        #expect(!fake(page: 1, of: 5).canGoToPrevious)
        #expect(!fake(page: 5, of: 5).canGoToNext)
    }

    @Test func lastIsOfferedOnlyWhenTheCountIsTheRealOne() {
        #expect(!fake(page: 2, of: 9, exact: false).canGoToLast)
        #expect(fake(page: 2, of: 9, exact: false).canGoToNext)
    }

    @Test func aListThatIsNotPagedOffersNoStep() {
        let list = fake(page: 1, of: 1)
        list.isPaged = false
        list.hasNext = true
        #expect(!list.canGoToNext && !list.canGoToPrevious)
    }

    @Test func nextMaySearchOnButEveryOtherMoveAsksForExactlyThatPage() async {
        let list = fake(page: 3, of: 5)
        await list.goToNextPage()
        await list.goToPreviousPage()
        await list.goToFirstPage()
        await list.goToLastPage()
        #expect(list.loads == ["4", "2!", "1!", "5!"])
    }

    @Test func aStepThatIsNotOfferedLoadsNothing() async {
        let list = fake(page: 1, of: 1)
        await list.goToNextPage()
        await list.goToPreviousPage()
        await list.goToFirstPage()
        await list.goToLastPage()
        #expect(list.loads.isEmpty)
    }

    @Test func aTypedPageIsClampedToTheRealCountAndOnlyToOneWhenTheCountIsALowerBound() async {
        let exact = fake(page: 2, of: 5)
        await exact.goToPage(99)
        await exact.goToPage(0)
        #expect(exact.loads == ["5!", "1!"])
        let window = fake(page: 2, of: 5, exact: false)
        await window.goToPage(99)
        await window.goToPage(-3)
        #expect(window.loads == ["99!", "1!"])
    }

    @Test func theCurrentPageOrALoadInFlightAsksForNothing() async {
        let list = fake(page: 2, of: 5)
        await list.goToPage(2)
        list.isLoadingPage = true
        await list.goToPage(4)
        #expect(list.loads.isEmpty)
    }

    @Test func theMenuStepsAreTheArrowsOwnMoves() async {
        let list = fake(page: 3, of: 5)
        for jump: PagerJump in [.first, .previous, .next, .last, .page(4)] { await list.perform(jump) }
        #expect(list.loads == ["1!", "2!", "4", "5!", "4!"])
    }

    @Test func theLowerBoundIsAtLeastOnePastThePageWhenANextPageExists() {
        #expect(PagerPageCount.lowerBound(last: 3, current: 9, hasNext: true) == 10)
        #expect(PagerPageCount.lowerBound(last: 3, current: 9, hasNext: false) == 9)
        #expect(PagerPageCount.lowerBound(last: 7, current: 2, hasNext: true) == 7)
    }

    @Test func theToolbarAnswersTheListsOwnState() {
        let list = fake(page: 2, of: 5, exact: false)
        let pager = list.pager
        #expect(pager.previous.enabled && pager.next.enabled && pager.first.enabled)
        #expect(pager.last?.enabled == false)
        if case .pageOf(let current, let total, let isExact) = pager.status {
            #expect(current == 2 && total == 5 && !isExact)
        } else {
            Issue.record("the status is « page x / y »")
        }
    }
}
