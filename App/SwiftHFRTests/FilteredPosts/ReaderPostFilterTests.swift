import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import Testing

/// #2031: the filtered posts are the topic's reader in a filter mode (`MessagesView.swift:3457-3464, 4767-4818, 5610-5626` @ 87fe0d1c).
@MainActor @Suite(.timeLimit(.minutes(5)))
struct ReaderPostFilterTests {
    private func reader(_ filter: ReaderPostFilter, pages: FakeTopicPages = FakeTopicPages()) async -> TopicReaderModel {
        let reader = filteredReader(filter, pages: pages)
        await reader.onAppear()
        return reader
    }

    @Test func theReaderOpensOnTheBatchWithoutARequest() async throws {
        let pages = FakeTopicPages()
        let filter = try await filterMode(FakeFilteredSource { _, _, _ in filteredBatch(start: 6, end: 6) })
        let reader = await reader(filter, pages: pages)
        #expect(pages.requests.isEmpty, "HFR would mark the topic read")
        #expect(reader.showsFilteredBatch && reader.page == filter.result.page)
        #expect(reader.document?.anchor == nil && reader.document?.keepsScrollPosition == false)
        #expect(ReaderTitleLine.subtitle(page: reader.page, filtered: reader.postFilter?.result) == "2 posts | 3 à 5")
        #expect(reader.replyTarget == nil && !reader.canQuote, "no answer form on a visitor's page, and no account to quote with")
    }

    /// « Résultats suivants » goes on from the page after the last one read, and the new batch takes the page's place, at its top.
    @Test func nextResultsReplaceTheBatch() async throws {
        let source = FakeFilteredSource { _, _, _ in filteredBatch(start: 6, end: 7, posts: 1) }
        let reader = await reader(try await filterMode(source))
        let first = try #require(reader.document?.token)
        await reader.showNextFilteredPosts()
        #expect(source.calls.map(\.page) == [6] && source.calls.first?.after == nil)
        #expect(reader.page?.messages.map(\.numreponse) == [600])
        #expect(reader.postFilter?.result.subtitle == "1 post | 6 à 7")
        #expect(reader.document?.token == first + 1 && reader.document?.keepsScrollPosition == false)
    }

    @Test func nothingLeftKeepsTheBatchSaysSoAndGreysTheButton() async throws {
        let source = FakeFilteredSource { _, _, _ in filteredBatch(start: 6, end: 9, posts: 0, finished: true) }
        let reader = await reader(try await filterMode(source))
        #expect(reader.postFilter?.canAdvance == true)
        await reader.showNextFilteredPosts()
        #expect(reader.menuFeedback == "Aucun autre post trouvé")
        #expect(reader.page?.messages.count == 2)
        #expect(reader.postFilter?.canAdvance == false)
        await reader.showNextFilteredPosts()
        #expect(source.calls.count == 1)
    }

    @Test func aBatchThatEndsTheTopicOffersNoNextResults() async throws {
        let source = FakeFilteredSource { _, _, _ in filteredBatch(start: 6, end: 6) }
        let reader = await reader(try await filterMode(source, isFinished: true))
        #expect(reader.postFilter?.canAdvance == false)
        await reader.showNextFilteredPosts()
        #expect(source.calls.isEmpty)
    }

    @Test func aFailureLeavesTheBatchAndCanBeTriedAgain() async throws {
        let calls = ReaderCallCounter()
        let source = FakeFilteredSource { _, _, _ throws(FilteredPostsError) in
            if calls.next() == 1 { throw .network(.timedOut) }
            return filteredBatch(start: 6, end: 6)
        }
        let filter = try await filterMode(source)
        let reader = await reader(filter)
        await reader.showNextFilteredPosts()
        #expect(filter.errorMessage == "Le forum n'a pas répondu à temps.")
        #expect(filter.canAdvance && reader.page?.messages.count == 2)
        await reader.showNextFilteredPosts()
        #expect(filter.errorMessage == nil && reader.page?.messages.first?.numreponse == 600)
    }

    @Test func aStoppedRunDeliversNothing() async throws {
        let gate = ReaderGate()
        let source = FakeFilteredSource { _, _, _ in
            await gate.wait()
            return filteredBatch(start: 6, end: 6)
        }
        let filter = try await filterMode(source)
        let reader = await reader(filter)
        let run = Task { await reader.showNextFilteredPosts() }
        await gate.untilArrived()
        #expect(filter.isAdvancing && !filter.canAdvance)
        filter.cancel()
        await gate.open()
        await run.value
        #expect(!filter.isAdvancing && filter.errorMessage == nil)
        #expect(filter.result.endPage == 5 && reader.page?.messages.count == 2)
    }

    @Test func theButtonHasLegacysWords() {
        let idle = FilteredPostsNextButton.label(isAdvancing: false), busy = FilteredPostsNextButton.label(isAdvancing: true)
        #expect(idle.title == "Résultats suivants" && idle.symbol == "arrow.forward")
        #expect(busy.title == "Filtrage..." && busy.symbol == "hourglass")
    }

    /// The « … » menu's page items (`navigateToPage`, `:4942-4958`): another page is the topic's own, under the same title line; the
    /// batch's own page only scrolls.
    @Test func aPagePickedInTheMenuShowsThatPageInTheSameMode() async throws {
        let pages = FakeTopicPages()
        let filter = try await filterMode(FakeFilteredSource { _, _, _ in filteredBatch(start: 6, end: 6) })
        let reader = await reader(filter, pages: pages)
        await reader.goToPage(5, atLastMessage: true)
        #expect(pages.requests.isEmpty && reader.scrollRequest?.anchor == 502)
        await reader.goToPage(1)
        #expect(pages.requests.map(\.page) == [1])
        #expect(!reader.showsFilteredBatch && reader.postFilter === filter)
        #expect(ReaderTitleLine.subtitle(page: reader.page, filtered: filter.result) == "2 posts | 3 à 5")
        await reader.showNextFilteredPosts()
        #expect(reader.showsFilteredBatch && reader.page?.messages.first?.numreponse == 600)
    }

    @Test func aSwipeChangesNoPage() async throws {
        let pages = FakeTopicPages()
        let reader = await reader(try await filterMode(FakeFilteredSource { _, _, _ in filteredBatch(start: 6, end: 6) }), pages: pages)
        reader.documentDidBecomeReady(token: try #require(reader.document?.token))
        await reader.swipe(.next)
        await reader.swipe(.previous)
        #expect(pages.requests.isEmpty)
    }

    /// The web view could not draw the batch: « Réessayer » shows it again, not a page of the topic.
    @Test func retryShowsTheBatchAgain() async throws {
        let pages = FakeTopicPages()
        let reader = await reader(try await filterMode(FakeFilteredSource { _, _, _ in filteredBatch(start: 6, end: 6) }), pages: pages)
        reader.documentDidFail(token: try #require(reader.document?.token))
        await reader.retry()
        #expect(pages.requests.isEmpty && reader.error == nil && reader.showsFilteredBatch)
    }
}

/// LOT-159 R12: a filtered post can be reported and its author blocked, from the reader's own menus (App Review guideline 1.2).
@MainActor
struct ReaderPostFilterMenuTests {
    private static let mail = "moderation@example.org"

    /// The reader of `filterMode`'s batch with the lists and the alert of the account `moi`, as `TopicReaderView` registers them.
    private func reader(
        alerts: ModeratorAlertModel, shared: @escaping @MainActor (URL) -> Void = { _ in }
    ) async throws -> TopicReaderModel {
        let filter = try await filterMode(FakeFilteredSource { _, _, _ in filteredBatch(start: 6, end: 6) })
        let options = ReaderRenderOptions(visibility: VisibilityPolicy(ownPseudo: "moi"))
        let reader = filteredReader(filter, renderOptions: { options })
        let lists = PseudoListManager(store: PseudoListStore(persistence: InMemoryPseudoListPersistence()), account: "moi")
        reader.install(MessageActionRegistry(
            reader.pseudoListHandlers(lists: lists, confirm: { _ in }, rebuild: {})
                + [LinkActionHandler(share: shared), alerts.handler, ProfileActionHandler { _, _ in }]
        ))
        await reader.onAppear()
        return reader
    }

    private func alerts() -> ModeratorAlertModel {
        ModeratorAlertModel(alerter: nil, mailAddress: Self.mail, confirm: { _ in }, openMail: { _ in })
    }

    @Test func anotherMembersPostCanBeReportedWithTheLinkOfItsPage() async throws {
        let alerts = alerts()
        var shared: [URL] = []
        let reader = try await reader(alerts: alerts) { shared.append($0) }
        reader.requestMenu(post: 301, source: .message, token: try #require(reader.document?.token))
        let menu = try #require(reader.presentedMenu)
        #expect(menu.entries == [.link, .alert])
        await reader.perform(.link, in: menu)
        #expect(shared.map(\.absoluteString) == ["https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=28563&page=3#t301"])
        await reader.perform(.alert, in: menu)
        #expect(alerts.pendingMail?.absoluteString.contains("page%3D3%23t301") == true)
    }

    /// A visitor's page links to the profile: a tap on the author opens it, as legacy.
    @Test func theAuthorsProfileOpens() async throws {
        let reader = try await reader(alerts: alerts())
        let menu = reader.requestMenu(post: 301, source: .avatar, token: try #require(reader.document?.token))
        #expect(menu?.entries == [.profile, .blocklist, .allowlist])
        #expect(reader.presentedMenu == nil)
    }

    /// The page has no edit link: the member's own post is known by its author.
    @Test func theUsersOwnPostIsNeitherReportedNorListed() async throws {
        let reader = try await reader(alerts: alerts())
        let token = try #require(reader.document?.token)
        reader.requestMenu(post: 502, source: .message, token: token)
        #expect(reader.presentedMenu?.entries == [.link])
        reader.dismissMenu()
        reader.requestMenu(post: 502, source: .avatar, token: token)
        #expect(reader.presentedMenu == nil)
    }
}

/// #2031: where the batch opens (`Favorites.swift:1012-1036, 879-898` @ 87fe0d1c): the reader of the row, in the list's own column.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct FilteredPostsNavigationTests {
    private func navigation() -> (NavigationModel, FakeTopicPages) {
        let pages = FakeTopicPages()
        let source = FakeFilteredSource { page, _, _ in filteredBatch(start: page, end: page) }
        let model = NavigationModel(
            dataSource: FakeDataSource(), topicPages: pages,
            filteredPosts: FilteredPostsServices(source: source, criteria: { FilteredPostsCriteria() }, normalizer: PlainNormalizer()),
            startupSource: .favorites
        )
        return (model, pages)
    }

    /// A favourite whose flag stands on page 2.
    private let row = TopicSummary(
        topicID: filterTopic, title: "Sujet", path: "/forum2.php?config=hfr.inc&cat=13&post=28563&page=2", pageCount: 9
    )

    private struct Filtered {
        let model: NavigationModel
        let pages: FakeTopicPages
        let reader: TopicReaderModel
    }

    private func filtered() async throws -> Filtered {
        let (model, pages) = navigation()
        model.filtering.start(opening: row)
        await model.filtering.settle()
        return Filtered(model: model, pages: pages, reader: try #require(model.reader(for: row)))
    }

    @Test func theBatchOpensAsTheReaderOfItsRow() async throws {
        let opened = try await filtered()
        let (model, reader) = (opened.model, opened.reader)
        #expect(model.selectedTopic == row && model.selectedHasReader)
        #expect(reader.postFilter != nil && reader.depth == 0)
        #expect(model.reader(for: row) === reader, "one reader per opening")
        #expect(model.filtering.isShowing(row.id), "the row is not marked opened")
        await reader.onAppear()
        #expect(reader.showsFilteredBatch && opened.pages.requests.isEmpty)
    }

    /// The topic already open gives way to its filtered posts: a new root of the column's stack.
    @Test func theBatchReplacesTheReaderOfTheSameRow() async throws {
        let (model, _) = navigation()
        model.selectedTopic = row
        let topic = try #require(model.reader(for: row))
        topic.follow(ReaderTarget(source: .topic(filterTopic), page: 4))
        let column = model.readerSlot.columnID(for: row.id)
        #expect(!model.filtering.isShowing(row.id))
        model.filtering.start(opening: row)
        await model.filtering.settle()
        #expect(model.reader(for: row) !== topic && model.reader(for: row)?.postFilter != nil)
        #expect(topic.linkedReader == nil && model.readerSlot.columnID(for: row.id) != column)
    }

    @Test func aTapOnTheRowOpensTheTopicItself() async throws {
        let opened = try await filtered()
        let (model, reader) = (opened.model, opened.reader)
        model.selectedTopic = row // the list's own write of an unchanged selection leaves the filter
        #expect(model.reader(for: row) === reader)
        model.filtering.onRowTap(row)
        let topic = try #require(model.reader(for: row))
        #expect(topic !== reader && topic.postFilter == nil && !model.filtering.isShowing(row.id))
        #expect(topic.requested.page == 2)
        // A second tap keeps the topic's reader.
        model.filtering.onRowTap(row)
        #expect(model.reader(for: row) === topic)
    }

    @Test func goingBackOrToAnotherTopicStopsTheFilter() async throws {
        let opened = try await filtered()
        let (model, reader) = (opened.model, opened.reader)
        model.selectedTopic = nil
        #expect(model.readerSlot.model == nil && !model.filtering.isShowing(row.id))
        #expect(reader.postFilter?.isAdvancing == false)
        model.selectedTopic = row
        #expect(model.reader(for: row)?.postFilter == nil)
    }
}
