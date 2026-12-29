import Foundation
import HFRClient
import HFRNetwork
import HFRParsing
@testable import SwiftHFR
import Testing

/// #1553: what the red row of a failed search says, and when it goes (`ForumSearchView.swift:80-99` @ 87fe0d1c).
@MainActor
struct ForumSearchErrorRowTests {
    /// Legacy's own sentence when no results page came (`ObjCForumSearchWorker.m:48-51` @ 87fe0d1c, #1553).
    @Test func aMissingResultsPageSaysLegacysSentence() async {
        let source = FakeSearchSource()
        source.searchHandler = { _ throws(ListLoadError) in
            throw LiveForumSearchSource.searchError(.noResultsPage(.missingElement("meta http-equiv=refresh")))
        }
        let search = ForumSearchModel(source: source)
        search.text = "ssd"
        await search.search()
        #expect(search.errorMessage == "Aucune page de résultats n'a été trouvée.")
    }

    /// Legacy never read the status of its POST's answer (`ObjCForumSearchWorker.m:40-52` @ 87fe0d1c).
    @Test func anHTTPErrorOfTheSearchSaysLegacysSentence() {
        let error = GlobalSearchError.network(.httpStatus(code: 503, url: URL(filePath: "/search.php")))
        let message = ForumSearchModel.errorMessage(for: LiveForumSearchSource.searchError(error))
        #expect(message == "Aucune page de résultats n'a été trouvée.")
        // A network failure keeps its short title (LOT-115).
        #expect(LiveForumSearchSource.searchError(.network(.offline)) == .offline)
    }

    /// Legacy clears the message as any load starts, and a stopped one leaves none (`ForumSearchView.swift:80-94` @ 87fe0d1c).
    @Test func aStoppedPageLoadDoesNotBringTheOldErrorBack() async {
        let source = FakeSearchSource()
        let search = ForumSearchModel(source: source)
        search.text = "ssd"
        await search.search()
        source.pageHandler = { _ throws(ListLoadError) in throw .timedOut }
        await search.goToNextPage()
        #expect(search.errorMessage != nil)
        let started = TestEvent()
        source.pageHandler = { _ throws(ListLoadError) in
            started.fire()
            try? await Task.sleep(for: .seconds(60))
            return searchPage(2)
        }
        let load = Task { await search.goToNextPage() }
        #expect(await started.wait(timeout: .seconds(60)))
        search.cancel()
        await load.value
        #expect(search.errorMessage == nil)
        #expect(search.loader.value?.page == 1)
    }
}
