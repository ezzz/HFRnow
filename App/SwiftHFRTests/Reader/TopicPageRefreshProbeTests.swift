import Foundation
import HFRModels
import HFRParsing
@testable import SwiftHFR
import Testing

/// #1700: a refresh at the end of the last page finds a page HFR opened meanwhile, as legacy's probe
/// (`TopicPageRefreshProbePolicy`, `HFRswift/Swift/Common.swift:1935-1956`; `maybeProbeNextPageAfterRefresh`,
/// `HFRswift/Swift/MessagesView.swift:3736-3775` @ 87fe0d1c).
struct TopicPageRefreshProbePolicyTests {
    private func policy(
        previous: (page: Int, max: Int) = (10, 10), loaded: (page: Int, max: Int) = (10, 10), atPageEnd: Bool = true
    ) -> TopicPageRefreshProbePolicy {
        TopicPageRefreshProbePolicy(
            previousPage: previous.page, previousMaxPage: previous.max, loadedPage: loaded.page, loadedMaxPage: loaded.max,
            atPageEnd: atPageEnd
        )
    }

    @Test func aRefreshAtTheEndOfTheLastPageProbesTheNextOne() {
        #expect(policy().nextPageToProbe == 11)
    }

    @Test func aRefreshAwayFromThePageEndProbesNothing() {
        #expect(policy(atPageEnd: false).nextPageToProbe == nil)
    }

    @Test func aRefreshOfAnEarlierPageProbesNothing() {
        #expect(policy(previous: (9, 10), loaded: (9, 10)).nextPageToProbe == nil)
    }

    @Test func aRefreshServedAnEarlierPageProbesNothing() {
        #expect(policy(loaded: (9, 9)).nextPageToProbe == nil)
    }

    @Test func aRefreshThatAlreadyNamesALaterPageProbesNothing() {
        #expect(policy(loaded: (10, 11)).nextPageToProbe == nil)
    }

    @Test func thePagerOfTheProbedPageGivesTheCount() {
        #expect(TopicPageRefreshProbePolicy.mergedMaxPage(currentMaxPage: 10, probeCurrentPage: 11, probeMaxPage: 11) == 11)
        // Past the end without a redirect: the number in the URL is no new page.
        #expect(TopicPageRefreshProbePolicy.mergedMaxPage(currentMaxPage: 144, probeCurrentPage: 145, probeMaxPage: 144) == 144)
        #expect(TopicPageRefreshProbePolicy.mergedMaxPage(currentMaxPage: 10, probeCurrentPage: 1, probeMaxPage: 1) == 10)
    }

    @Test func withoutAPagerTheProbedPageGivesTheCount() {
        #expect(TopicPageRefreshProbePolicy.mergedMaxPage(currentMaxPage: 10, probeCurrentPage: 11, probeMaxPage: nil) == 11)
        #expect(TopicPageRefreshProbePolicy.mergedMaxPage(currentMaxPage: 10, probeCurrentPage: nil, probeMaxPage: nil) == 10)
    }
}

/// The probe in the reader's model: what it asks for, what it changes and what drops it.
@MainActor
struct TopicPageRefreshProbeTests {
    /// Page `number` as HFR serves it when the topic has `last` pages (past the end: the last page, `R24`).
    nonisolated private static func served(_ number: Int, last: Int) -> ReaderPage {
        var page = readerPage(page: min(number, last), maxPage: last)
        page.pagerMaxPage = last
        return page
    }

    /// A reader on the last page (5) of a topic whose refreshed page still says 5 pages while `probe` answers for page 6.
    private func makeReader(
        page: Int = 5, source: ReaderTarget.Source = .topic(readerTopic),
        probe: @escaping FakeTopicPages.Handler = { _ in Self.served(6, last: 6) }
    ) async -> (TopicReaderModel, FakeTopicPages) {
        let pages = FakeTopicPages { target async throws(ListLoadError) in
            if target.page > 5 { return try await probe(target) }
            return Self.served(target.page, last: 5)
        }
        let reader = TopicReaderModel(target: ReaderTarget(source: source, page: page), title: "Sujet", source: pages)
        await reader.onAppear()
        return (reader, pages)
    }

    @Test func theNewPageIsFoundAndNothingElseChanges() async {
        let (reader, pages) = await makeReader()
        await reader.refresh(atPageEnd: true)
        let document = reader.document
        let shown = reader.shown
        #expect(!reader.canGoToNext)
        await reader.probeTask?.value
        #expect(pages.requests.map(\.page) == [5, 5, 6], "one probe for one refresh")
        #expect(reader.page?.maxPage == 6)
        #expect(reader.canGoToNext)
        #expect(reader.page?.currentPage == 5)
        #expect(reader.page?.messages == Self.served(5, last: 5).messages)
        #expect(reader.shown == shown)
        #expect(reader.document?.token == document?.token, "the page on screen is not drawn again, so its place stays")
        #expect(reader.scrollRequest == nil)
        #expect(!reader.isLoading)
    }

    @Test func thePageButtonsRefreshPassesThePageEnd() async {
        let (reader, pages) = await makeReader()
        await ReaderRefresh.run(model: reader, controller: nil, atPageEnd: true) {}
        await reader.probeTask?.value
        #expect(pages.requests.map(\.page) == [5, 5, 6])
        #expect(reader.page?.maxPage == 6)
    }

    @Test func withoutANewPageTheCountStays() async {
        let (reader, pages) = await makeReader(probe: { _ in Self.served(6, last: 5) })
        await reader.refresh(atPageEnd: true)
        await reader.probeTask?.value
        #expect(pages.requests.map(\.page) == [5, 5, 6])
        #expect(reader.page?.maxPage == 5)
        #expect(!reader.canGoToNext)
    }

    @Test func aFailedProbeIsSilentAndNotRepeated() async {
        let (reader, pages) = await makeReader(probe: { _ throws(ListLoadError) in throw .offline })
        await reader.refresh(atPageEnd: true)
        await reader.probeTask?.value
        #expect(pages.requests.map(\.page) == [5, 5, 6])
        #expect(reader.error == nil)
        #expect(reader.page?.maxPage == 5)
    }

    @Test func aRefreshAwayFromTheEndOrOnAnEarlierPageAsksNothingMore() async {
        let (last, lastPages) = await makeReader()
        await last.refresh()
        #expect(last.probeTask == nil)
        #expect(lastPages.requests.map(\.page) == [5, 5])
        let (earlier, earlierPages) = await makeReader(page: 4)
        await earlier.refresh(atPageEnd: true)
        #expect(earlier.probeTask == nil)
        #expect(earlierPages.requests.map(\.page) == [4, 4])
    }

    @Test func aFailedRefreshProbesNothing() async {
        let (reader, pages) = await makeReader()
        pages.handler = { _ throws(ListLoadError) in throw .offline }
        await reader.refresh(atPageEnd: true)
        #expect(reader.probeTask == nil)
        #expect(reader.error == .offline)
    }

    @Test func theQuoteViewHasNoNextPageToProbe() async {
        let link = HFRQuotingLink(topic: readerTopic, subcategory: nil, numreponse: 100)
        let (reader, _) = await makeReader(source: .quotingMessages(link))
        await reader.refresh(atPageEnd: true)
        #expect(reader.probeTask == nil)
    }

    /// The member turned the page while the probe ran: its answer is for a page no longer shown.
    @Test func anAnswerThatComesAfterThePageChangedIsDropped() async {
        let gate = ReaderGate()
        let (reader, pages) = await makeReader(probe: { _ in
            await gate.wait()
            return Self.served(6, last: 6)
        })
        await reader.refresh(atPageEnd: true)
        let probe = reader.probeTask
        await gate.untilArrived()
        await reader.goToPage(3)
        await gate.open()
        await probe?.value
        #expect(pages.requests.map(\.page) == [5, 5, 6, 3])
        #expect(reader.page?.currentPage == 3)
        #expect(reader.page?.maxPage == 5)
    }

    /// `R24`: the last page (2201). Served in place for page 2202, it would name page 2202 by its URL alone; its pager still ends at 2201.
    @Test func thePagersLastPageIsKeptApartFromThePageOfTheURL() throws {
        let html = try #require(String(data: LiveTopicPageSourceTests.capture("R24-topic-beyond-last-page-anon.html"), encoding: .utf8))
        let past = url("https://forum.hardware.fr/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_2202.htm")
        let page = try LiveTopicPageSource.parse(html, pageURL: past, normalizer: LiveTopicPageSourceTests.MarkingNormalizer())
        #expect(page.maxPage == 2202)
        #expect(page.pagerMaxPage == 2201)
    }
}
