import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRParsing
import HFRStorage
@testable import SwiftHFR
import Testing

/// #1701: each filtered post links to its place in the topic (`LinkItem.m:243-250` @ 87fe0d1c), and the link opens a reader above
/// the filtered posts (`openInternalTopic`, `MessagesView.swift:3996-4027`).
@MainActor @Suite(.timeLimit(.minutes(5)))
struct FilteredPostsLinkTests {
    /// The reader of a batch of two posts read on pages 3 and 5, loaded.
    private func shown(_ pages: FakeTopicPages = FakeTopicPages()) async throws -> TopicReaderModel {
        let filter = try await filterMode(FakeFilteredSource { _, _, _ in filteredBatch(start: 6, end: 6) })
        let reader = filteredReader(filter, pages: pages)
        await reader.onAppear()
        return reader
    }

    @Test func eachPostCarriesTheLinkOfItsPageAndMessage() async throws {
        let messages = try #require(await shown().page).messages
        #expect(messages.map { $0.unfilteredLink?.title } == [
            "Voir dans le sujet non filtré - page 3", "Voir dans le sujet non filtré - page 5"
        ])
        #expect(messages.map { $0.unfilteredLink?.url.absoluteString } == [
            "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=28563&page=3#t301",
            "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=28563&page=5#t502"
        ])
    }

    @Test func theLinkIsDrawnBeforeTheTextOfAFilteredPostOnly() async throws {
        var message = try #require(await shown().page?.messages.last)
        let filtered = TopicHTMLBuilder.article(for: message, options: ReaderRenderOptions())
        #expect(filtered.contains(
            "<div class=\"content\"><a class=\"filteredpostlink\" href=\"https://forum.hardware.fr/forum2.php?config=hfr.inc&amp;cat=13"
                + "&amp;post=28563&amp;page=5#t502\">Voir dans le sujet non filtré - page 5</a><p>texte</p>"
        ))
        message.unfilteredLink = nil
        #expect(!TopicHTMLBuilder.article(for: message, options: ReaderRenderOptions()).contains("filteredpostlink"))
    }

    /// The batch stands on page 5, the page of its last post: the link of that very post must still open the topic, not scroll the batch.
    @Test func aTapOpensTheTopicAtThatPageAndMessageAboveThePosts() async throws {
        let pages = FakeTopicPages()
        let filtered = try await shown(pages)
        let link = try #require(filtered.page?.messages.last?.unfilteredLink)
        guard case .reader(let target) = filtered.action(forLink: link.url, defaultBrowser: false) else {
            Issue.record("the link opens no reader")
            return
        }
        filtered.follow(target)
        let reader = try #require(filtered.linkedReader)
        #expect(reader.requested == ReaderTarget(source: .topic(filterTopic), page: 5, anchor: 502))
        #expect(reader.initialTitle == "Sujet")
        #expect(reader.depth == 1, "legacy's stack capsule: the filtered posts are under it")
        #expect(reader.postFilter == nil && filtered.scrollRequest == nil)
        #expect(pages.requests.isEmpty, "the reader loads when it appears")
        filtered.closeLinkedReader()
        #expect(filtered.showsFilteredBatch && filtered.page?.messages.count == 2)
    }
}

/// Two posts of `auteur` and `moi` read on pages 3 and 5, then what `source` answers for « Résultats suivants ».
@MainActor
func filterMode(_ source: FakeFilteredSource, isFinished: Bool = false) async throws -> ReaderPostFilter {
    let posts = [(3, 301, "auteur"), (5, 502, "moi")].map { page, number, author in
        FilteredPost(
            page: page, block: MessageBlock(numreponse: number, author: author, dateText: "", contentHTML: "<p>texte</p>"), quotes: [],
            actions: MessageActions(
                quoteURL: quoteLink(number), profileURL: number == 301 ? url("https://forum.hardware.fr/hfr/profil-1234.htm") : nil
            )
        )
    }
    let batch = FilteredPostsBatch(posts: posts, startPage: 3, endPage: 5, maxPage: 9, isFinished: isFinished)
    let normalizer = PlainNormalizer()
    return ReaderPostFilter(
        result: try await FilteredPostsModel.result(of: batch, topic: filterTopic, title: "Sujet", normalizer: normalizer),
        services: FilteredPostsServices(source: source, criteria: { FilteredPostsCriteria() }, normalizer: normalizer)
    )
}

/// The reader `ReaderSlot.open(id:title:filter:)` makes.
@MainActor
func filteredReader(
    _ filter: ReaderPostFilter, pages: FakeTopicPages = FakeTopicPages(),
    renderOptions: @escaping @Sendable () -> ReaderRenderOptions = { ReaderRenderOptions() }
) -> TopicReaderModel {
    TopicReaderModel(
        target: ReaderTarget(source: .topic(filter.result.topic), page: filter.result.endPage), title: "Sujet", source: pages,
        renderOptions: renderOptions, postFilter: filter
    )
}

/// A message's content as it is.
struct PlainNormalizer: MessageContentNormalizing {
    func normalize(contentHTML: String, pageURL: URL) throws(ParsingError) -> MessageContent { MessageContent(html: contentHTML) }
}

/// Reader services with no network behind them.
@MainActor
func filteredPostsReaderServices() -> ReaderServices {
    ReaderServices(
        imageFetcher: ReaderImageFetcher(transport: MockTransport(replies: [])),
        settings: .live(store: InMemorySettingsStore(), pseudo: nil, pseudoLists: { PseudoLists() }),
        profiles: FakeUserProfiles([])
    )
}
