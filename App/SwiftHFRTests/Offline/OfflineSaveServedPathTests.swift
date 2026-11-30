import Foundation
import HFRModels
import HFRNetwork
@testable import SwiftHFR
import Testing

/// #1504: each page of a save is asked from the previous page's served URL. Kept apart from `OfflineSaveTests` for the
/// type body length limit; the helpers are that suite's.
extension OfflineSaveTests {
    /// #1504: a page asked from the previous page's served URL goes to its canonical path, one request instead of the
    /// `forum2.php` redirects (HFR-PROTOCOL R5); the first page of a save has no served page and stays on `forum2.php`.
    @Test func theNextPageIsAskedAtTheServedCanonicalPath() async throws {
        let body = try Self.response("R20-topic-p1-anon.html", url: Self.canonical)
        let anonymous = MockTransport { _ in body }
        let fetcher = LiveOfflinePageFetcher(
            fetcher: PageFetcher(session: MockTransport(replies: []), anonymous: anonymous), normalizer: LiveContentNormalizer()
        )
        let first = try await fetcher.fetch(topic: OfflineCorpus.pizza, page: 1, servedAt: nil)
        _ = try await fetcher.fetch(topic: OfflineCorpus.pizza, page: 2, servedAt: first.servedAt)
        let paths = await anonymous.requests.map(\.url.path)
        #expect(paths == ["/forum2.php", "/hfr/Discussions/Cuisine/pizza-maison-sujet_28563_2.htm"])
    }

    @Test func aSaveCarriesEachServedPageToTheNextRequest() async throws {
        let cache = try OfflineTempCache()
        defer { cache.cleanUp() }
        let html = try OfflineCorpus.html("R20-topic-p1-anon.html")
        let fetcher = FakeOfflineFetcher { page throws(ListLoadError) in
            FetchedOfflinePage(html: html, page: page, servedAt: URL(string: "https://forum.hardware.fr/served/\(page)"))
        }
        let saver = Self.model(cache, fetcher: fetcher)
        await saver.save(topic: OfflineCorpus.pizza, title: "Pizza maison", pages: 1...3)
        #expect(fetcher.servedPages.map { $0?.lastPathComponent } == [nil, "1", "2"])
    }
}
