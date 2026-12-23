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
    private struct PassNormalizer: MessageContentNormalizing {
        func normalize(contentHTML: String, pageURL: URL) throws(ParsingError) -> MessageContent {
            MessageContent(html: contentHTML)
        }
    }

    /// Two posts read on pages 3 and 5.
    nonisolated private static func batch() -> FilteredPostsBatch {
        let posts = [(3, 301), (5, 502)].map { page, number in
            FilteredPost(
                page: page, block: MessageBlock(numreponse: number, author: "auteur", dateText: "", contentHTML: "<p>texte</p>"), quotes: []
            )
        }
        return FilteredPostsBatch(posts: posts, startPage: 3, endPage: 5, maxPage: 9, isFinished: false)
    }

    /// The model showing that batch, over a reader source that answers any page.
    private func shown(_ pages: FakeTopicPages = FakeTopicPages()) async -> FilteredPostsModel {
        let source = FakeFilteredSource { _, _, _ in Self.batch() }
        let model = FilteredPostsModel(
            services: FilteredPostsServices(source: source, criteria: { FilteredPostsCriteria() }, normalizer: PassNormalizer()),
            topicPages: pages
        )
        model.start(topic: filterTopic, title: "Sujet", page: 3, after: nil)
        await model.settle()
        return model
    }

    @Test func eachPostCarriesTheLinkOfItsPageAndMessage() async throws {
        let result = try #require(await shown().result)
        let messages = result.page.messages
        #expect(messages.map { $0.unfilteredLink?.title } == [
            "Voir dans le sujet non filtré - page 3", "Voir dans le sujet non filtré - page 5"
        ])
        #expect(messages.map { $0.unfilteredLink?.url.absoluteString } == [
            "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=28563&page=3#t301",
            "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=28563&page=5#t502"
        ])
    }

    @Test func theLinkIsDrawnBeforeTheTextOfAFilteredPostOnly() async throws {
        var message = try #require(await shown().result?.page.messages.last)
        let filtered = TopicHTMLBuilder.article(for: message, options: ReaderRenderOptions())
        #expect(filtered.contains(
            "<div class=\"content\"><a class=\"filteredpostlink\" href=\"https://forum.hardware.fr/forum2.php?config=hfr.inc&amp;cat=13"
                + "&amp;post=28563&amp;page=5#t502\">Voir dans le sujet non filtré - page 5</a><p>texte</p>"
        ))
        message.unfilteredLink = nil
        #expect(!TopicHTMLBuilder.article(for: message, options: ReaderRenderOptions()).contains("filteredpostlink"))
    }

    @Test func aTapOpensTheTopicAtThatPageAndMessageAboveThePosts() async throws {
        let pages = FakeTopicPages()
        let model = await shown(pages)
        let link = try #require(model.result?.page.messages.last?.unfilteredLink)
        #expect(model.follow(link: link.url))
        let reader = try #require(model.linkedReader)
        #expect(reader.requested == ReaderTarget(source: .topic(filterTopic), page: 5, anchor: 502))
        #expect(reader.initialTitle == "Sujet")
        #expect(reader.depth == 1, "legacy's stack capsule: the filtered posts are under it")
        #expect(pages.requests.isEmpty, "the reader loads when it appears")
        // A second tap while it is on its way changes nothing; back finds the same batch.
        let other = try #require(model.result?.page.messages.first?.unfilteredLink)
        #expect(model.follow(link: other.url))
        #expect(model.linkedReader === reader)
        model.closeLinkedReader()
        #expect(model.linkedReader == nil && model.result?.count == 2)
    }

    /// What decides that the sheet coming back from the reader keeps its document: the batch it drew, not another one.
    @Test func theBatchDrawnIsNotDrawnAgain() async throws {
        let result = try #require(await shown().result)
        let menus = FilteredPostsMenuModel(services: filteredPostsReaderServices(), copy: { _ in }, openMail: { _ in })
        #expect(!menus.hasDrawn(result))
        _ = menus.document(for: result, token: 1, keepsScrollPosition: false)
        #expect(menus.hasDrawn(result))
        #expect(menus.hasDrawn(result.markingFinished()), "finished is no new page")
        let next = try await FilteredPostsModel.result(
            of: filteredBatch(start: 6, end: 6), topic: filterTopic, title: "Sujet", normalizer: PassNormalizer()
        )
        #expect(!menus.hasDrawn(next))
    }

    @Test(arguments: ["https://example.org/page", "https://forum.hardware.fr/hfr/profil-1234.htm"])
    func anythingButATopicIsLeftToTheBrowser(link: String) async throws {
        let model = await shown()
        let address = try #require(URL(string: link))
        #expect(!model.follow(link: address))
        #expect(model.linkedReader == nil)
    }

    @Test func closingTheFilteredPostsClosesTheReaderAboveThem() async throws {
        let model = await shown()
        let link = try #require(model.result?.page.messages.first?.unfilteredLink)
        _ = model.follow(link: link.url)
        model.closeResult()
        #expect(model.linkedReader == nil && model.result == nil)
    }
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
