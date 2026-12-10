import Foundation
import HFRModels
import HFRNetwork
import HFRParsing

/// A topic page fetched for saving: the HTML and the page number HFR served (it may differ from the one asked, R24).
struct FetchedOfflinePage: Sendable, Equatable {
    let html: String
    let page: Int
    /// Where HFR served it from, so the next page is asked at its canonical path (#1504, #1394); nil when unknown.
    var servedAt: URL?
}

/// Fetches the pages to save. The implementation must not use the account session (see `LiveOfflinePageFetcher`).
protocol OfflinePageFetching: Sendable {
    /// `servedAt` is the page the previous `fetch` of this topic was served from, when there is one.
    func fetch(topic: TopicID, page: Int, servedAt: URL?) async throws(ListLoadError) -> FetchedOfflinePage
}

/// Fetches without cookies, whatever the page: a logged-in read would mark the topic's flags read (HFR-PROTOCOL §7 E25, LOT-045)
/// and put the account's `hash_check` in the page, which the store refuses. A page that is not a topic page (maintenance, a
/// refusal notice) is never handed on: the store would keep it as the topic's page.
struct LiveOfflinePageFetcher: OfflinePageFetching {
    let fetcher: PageFetcher

    func fetch(topic: TopicID, page: Int, servedAt: URL?) async throws(ListLoadError) -> FetchedOfflinePage {
        let fetched: FetchedTopicPage
        do throws(NetworkError) {
            fetched = try await fetcher.topicPage(topic: topic, page: page, servedAt: servedAt, as: .anonymous)
        } catch {
            throw ListLoadError(error)
        }
        // Only the canonical URL says which page HFR served; without it nothing can be filed under a page number.
        guard let location = fetched.location, location.topic == topic.topic else { throw .unreadable }
        // A page whose content the normaliser would refuse is saved now and fails when read offline (`savedPageUnreadable`):
        // the normaliser is not run for a yes/no question.
        // "Has at least one message" needs the block parser alone, on one document: no metadata, action, poll or normalisation (#1497).
        let hasMessage: Bool
        do throws(ParsingError) {
            hasMessage = try !MessageBlockParser.blocks(in: fetched.page.text).isEmpty
        } catch {
            throw .unreadable
        }
        guard hasMessage else {
            // HFR's maintenance page is reported as such, as when the full pipeline classified an empty page (#1497).
            _ = try LiveTopicPageSource.notice(in: fetched.page.text, pageURL: fetched.page.finalURL)
            throw .unreadable
        }
        return FetchedOfflinePage(html: fetched.page.text, page: location.page, servedAt: fetched.page.finalURL)
    }
}
