import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// #2037: what legacy's forum search does with a banned word, on « Annuler » and on leaving.
@MainActor
struct ForumSearchLegacyTests {
    /// Legacy searches for a fixed text instead, and says nothing (`ObjCForumSearchWorker.m:150-156` @ 87fe0d1c, #2037).
    @Test(arguments: ["Mon JailBreak iOS", "cydia", "penguin", "un Apple JB"])
    func aTextWithABannedWordIsReplacedWithoutAWord(text: String) async {
        let source = FakeSearchSource()
        let search = ForumSearchModel(source: source)
        search.text = text
        await search.search()
        #expect(source.sentQueries.map(\.text) == ["SSBEb24ndCBXYW50IHRvIExpdmUgb24gVGhpcyBQbGFuZXQgQW55bW9yZQ=="])
        #expect(search.text == text, "the field keeps what was typed")
        #expect(search.loader.error == nil)
    }

    @Test func aTextNearABannedWordIsSentAsTyped() {
        for text in ["pingouin", "apple", "jail break"] { #expect(ForumSearchModel.sentText(for: text) == text) }
        // The replacement holds none of the words: the engine, which refuses them, lets it through.
        #expect(ForumSearchModel.sentText(for: ForumSearchModel.replacementText) == ForumSearchModel.replacementText)
    }

    /// « 1 / 12 » between the arrows, the last page HFR's pager links to (`ForumSearchView.swift:390-412` @ 87fe0d1c, #2056).
    @Test func thePagerSaysThePageAndTheLastOne() throws {
        let page = TopicListPage(topics: [], navigation: PageNavigation(current: 1, last: 12, nextPath: "/next"))
        #expect(SearchContent(page: page).pageCount == 12)
        #expect(PagerPageMenu(current: 1, total: 12).label == "1 / 12")
        // A pager without numbers still counts the page after this one.
        let next = TopicListPage(topics: [], navigation: PageNavigation(current: 3, nextPath: "/next"))
        #expect(SearchContent(page: next).pageCount == 4)
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Search/ForumSearchView.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("status: .pageOf(content.page, content.pageCount)"))
    }

    /// A failed load is one red text in the results section, above the rows kept: no icon, no detail, no button
    /// (`ForumSearchView.swift:209-250` @ 87fe0d1c, #1553).
    @Test func theErrorRowIsOneRedTextInTheResultsSection() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Search/ForumSearchView.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        let section = try #require(text.range(of: "ThemedSection(verbatim: summary(content))"))
        let row = try #require(text.range(of: "Text(errorMessage).foregroundStyle(.red)"))
        let rows = try #require(text.range(of: "ForEach(content?.topics ?? [])"))
        #expect(section.upperBound <= row.lowerBound && row.upperBound <= rows.lowerBound)
        for added in ["Réessayer", "error.symbol", "error.detail"] { #expect(!text.contains(added), "\(added)") }
    }

    /// Leaving the screen or « Annuler » stops the search; the rows on screen stay (`ForumSearchView.swift:61-65, 160-162` @ 87fe0d1c).
    @Test func aCancelledSearchStopsAndKeepsTheRows() async {
        let source = FakeSearchSource()
        let search = ForumSearchModel(source: source)
        search.text = "ssd"
        await search.search()
        let started = TestEvent()
        source.pageHandler = { _ throws(ListLoadError) in
            started.fire()
            try? await Task.sleep(for: .seconds(60))
            return searchPage(2)
        }
        let load = Task { await search.goToNextPage() }
        #expect(await started.wait(timeout: .seconds(60)))
        search.cancel()
        #expect(!search.loader.isLoading)
        await load.value
        #expect(search.loader.value?.page == 1)
        #expect(search.loader.error == nil)
    }

    /// A new query runs over the previous one's rows, and leaves them when it is stopped: only a result or a failure replaces them
    /// (`ForumSearchView.swift:78-99` @ 87fe0d1c).
    @Test func aNewQueryStoppedKeepsThePreviousRows() async {
        let source = FakeSearchSource()
        let search = ForumSearchModel(source: source)
        search.text = "ssd"
        await search.search()
        let rows = search.loader.value
        let started = TestEvent()
        source.searchHandler = { _ throws(ListLoadError) in
            started.fire()
            try? await Task.sleep(for: .seconds(60))
            return searchPage(2)
        }
        search.text = "nvme"
        let load = Task { await search.search() }
        #expect(await started.wait(timeout: .seconds(60)))
        #expect(rows != nil && search.loader.value == rows)
        #expect(!search.canGoToNext, "no page of the previous query while the new one runs")
        search.cancel()
        await load.value
        #expect(search.loader.value == rows && search.loader.error == nil && search.canGoToNext)
    }

    /// The failure of an earlier query goes when a new one starts, and does not come back when that one is stopped (`:82`).
    @Test func aStoppedQueryDoesNotBringBackAnEarlierFailure() async {
        let source = FakeSearchSource()
        source.searchHandler = { _ throws(ListLoadError) in throw .offline }
        let search = ForumSearchModel(source: source)
        search.text = "ssd"
        await search.search()
        #expect(search.loader.error == .offline)
        let started = TestEvent()
        source.searchHandler = { _ throws(ListLoadError) in
            started.fire()
            try? await Task.sleep(for: .seconds(60))
            return searchPage(1)
        }
        let load = Task { await search.search() }
        #expect(await started.wait(timeout: .seconds(60)))
        search.cancel()
        await load.value
        #expect(search.loader.error == nil && search.loader.value == nil)
    }

    @Test func theScreenHasTheMagnifierAndStopsOnLeaving() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Search/ForumSearchView.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        #expect(source.contains(#"Button("Lancer la recherche", systemImage: "magnifyingglass", action: submit)"#))
        #expect(source.contains("ToolbarItem(placement: .topBarTrailing) { ForumSearchToolbarButton("))
        #expect(source.contains(".onDisappear(perform: cancel)"))
    }
}
