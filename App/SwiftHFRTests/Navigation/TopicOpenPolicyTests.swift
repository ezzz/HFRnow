import Foundation
import HFRModels
import HFRParsing
@testable import SwiftHFR
import Testing

/// Where a tap on a topic row opens the topic: legacy's `TopicOpenPolicy` (`HFRswift/Swift/Common.swift:2674-2750` @ 87fe0d1c, #1715),
/// one test per branch, on rows with the links HFR serves (`R1233a`: a flag link ends in `#t<numreponse>`, a last-post link in `#bas`).
struct TopicOpenPolicyTests {
    private static let topicID = TopicID(category: .forum(13), topic: 9_800_001)

    private static func link(page: Int, _ fragment: String = "") -> String {
        "/forum2.php?config=hfr.inc&cat=13&subcat=960001&post=9800001&page=\(page)&p=1&sondage=0&owntopic=0&trash=0&trash_post=0"
            + "&print=0&numreponse=0&quote_only=0&new=0&nojs=0\(fragment)"
    }

    /// A forum row of a 201-page topic, with its flag on page 101 when `flagged`.
    private func forumRow(_ state: TopicReadState, flagged: Bool) -> TopicSummary {
        TopicSummary(
            topicID: Self.topicID, title: "Sujet", path: Self.link(page: 1), pageCount: 201, lastPagePath: Self.link(page: 201),
            lastPost: LastPost(author: "user1", path: Self.link(page: 201, "#bas")),
            flag: flagged ? .yellow : nil, flagPath: flagged ? Self.link(page: 101, "#t77") : nil, currentPage: flagged ? 101 : nil,
            readState: state
        )
    }

    /// The same row as `FavoritesParser` gives it: its own link is the flag link, else the last post's.
    private func favouriteRow(flagged: Bool) -> TopicSummary {
        var row = forumRow(.unknown, flagged: flagged)
        row.firstPagePath = row.path
        row.path = flagged ? Self.link(page: 101, "#t77") : Self.link(page: 201, "#bas")
        row.currentPage = flagged ? 101 : 201
        return row
    }

    private static func page(_ number: Int, anchor: Int? = nil) -> TopicOpening {
        TopicOpening(target: ReaderTarget(source: .topic(topicID), page: number, anchor: anchor))
    }

    private static let lastPost = TopicOpening(target: ReaderTarget(source: .topic(topicID), page: 201), atLastMessage: true)
    private static let flag = page(101, anchor: 77)

    // MARK: Category lists

    @Test(arguments: [TopicListFilter.all, .favorites, .flagged, .read], [true, false])
    func aForumRowReadWhenLoadedOpensAtItsLastPostEvenWithAFlag(filter: TopicListFilter, flagged: Bool) {
        #expect(TopicOpenPolicy.opening(of: forumRow(.read, flagged: flagged), in: .forum(filter: filter)) == Self.lastPost)
    }

    @Test(arguments: [TopicListFilter.all, .favorites, .flagged, .read])
    func anUnreadForumRowOpensAtItsFlag(filter: TopicListFilter) {
        #expect(TopicOpenPolicy.opening(of: forumRow(.unread, flagged: true), in: .forum(filter: filter)) == Self.flag)
    }

    @Test(arguments: [TopicListFilter.favorites, .flagged, .read])
    func anUnreadForumRowWithoutFlagLinkOpensAtItsLastPostUnderAFilter(filter: TopicListFilter) {
        #expect(TopicOpenPolicy.opening(of: forumRow(.unread, flagged: false), in: .forum(filter: filter)) == Self.lastPost)
    }

    @Test func anUnreadForumRowWithoutFlagLinkOpensAtItsOwnLinkUnderTous() {
        #expect(TopicOpenPolicy.opening(of: forumRow(.unread, flagged: false), in: .forum(filter: .all)) == Self.page(1))
    }

    @Test func aReadRowWithoutALastPostLinkOpensItsLastPage() {
        var row = forumRow(.read, flagged: true)
        row.lastPost = nil
        #expect(TopicOpenPolicy.opening(of: row, in: .forum(filter: .all)) == Self.page(201))
    }

    /// Under a filter an unread row without flag link falls back to its own link, not to its last page (`Common.swift:2696-2701`).
    @Test func aFilteredRowWithoutFlagNorLastPostLinkOpensItsOwnLink() {
        var row = forumRow(.unread, flagged: false)
        row.lastPost = nil
        #expect(TopicOpenPolicy.opening(of: row, in: .forum(filter: .favorites)) == Self.page(1))
    }

    @Test func aReadRowWithoutAUsableLinkOpensItsTopicsLastPage() {
        let row = TopicSummary(topicID: Self.topicID, title: "Sujet", path: "/x", pageCount: 201, currentPage: 3, readState: .read)
        #expect(TopicOpenPolicy.opening(of: row, in: .forum(filter: .all)) == Self.page(201))
        let nothing = TopicSummary(title: "Sujet", path: "/x", readState: .read)
        #expect(TopicOpenPolicy.opening(of: nothing, in: .forum(filter: .all)) == nil)
    }

    @Test func aLastPostLinkThatNamesAMessageOpensAtThatMessage() {
        var row = forumRow(.read, flagged: false)
        row.lastPost = LastPost(author: "user1", path: Self.link(page: 201, "#t99"))
        #expect(TopicOpenPolicy.opening(of: row, in: .forum(filter: .all)) == Self.page(201, anchor: 99))
    }

    // MARK: Favoris

    @Test func aFlagsAndFavouritesRowOpensAtItsFlagElseAtItsLastPost() {
        #expect(TopicOpenPolicy.opening(of: favouriteRow(flagged: true), in: .flagsAndFavorites) == Self.flag)
        #expect(TopicOpenPolicy.opening(of: favouriteRow(flagged: false), in: .flagsAndFavorites) == Self.lastPost)
    }

    @Test func aFavouritesOnlyRowOpensAtItsFlagUntilItIsOpenedOrMarkedRead() {
        let row = favouriteRow(flagged: true)
        #expect(TopicOpenPolicy.opening(of: row, in: .favoritesOnly(isMarkedRead: false)) == Self.flag)
        #expect(TopicOpenPolicy.opening(of: row, in: .favoritesOnly(isMarkedRead: true)) == Self.lastPost)
    }

    @Test(arguments: [true, false])
    func aFavouritesOnlyRowWithoutFlagLinkOpensAtItsLastPost(isMarkedRead: Bool) {
        let context = TopicOpenPolicy.Context.favoritesOnly(isMarkedRead: isMarkedRead)
        #expect(TopicOpenPolicy.opening(of: favouriteRow(flagged: false), in: context) == Self.lastPost)
    }

    // MARK: Search

    @Test func aSearchResultOpensAtItsMatchElseAtItsOwnLinkNeverAtItsFlag() {
        var row = forumRow(.read, flagged: true)
        #expect(TopicOpenPolicy.opening(of: row, in: .globalSearch) == Self.page(1))
        row.searchHit = SearchHit(postPath: Self.link(page: 1).replacing("numreponse=0", with: "numreponse=55"), snippet: "…")
        #expect(TopicOpenPolicy.opening(of: row, in: .globalSearch)?.target.numreponse == 55)
    }

    // MARK: Captures

    /// The rows HFR served on the Favoris and Suivis filters: a read one (`alt="Off"`, no flag link) opens at the end of its last page,
    /// an unread one at its flag.
    @Test(arguments: ["R1233a-list-cat13-favoris-app-url", "R1233b-list-cat13-suivis-app-url"])
    func theCapturedRowsOpenAtTheirLastPostOrTheirFlag(capture: String) throws {
        var root = URL(filePath: #filePath)
        for _ in 0..<4 { root.deleteLastPathComponent() }
        let url = root.appending(path: "Packages/HFRKit/Tests/HFRParsingTests/Fixtures/captures/\(capture).html")
        let html = try #require(String(bytes: Data(contentsOf: url), encoding: .utf8))
        let rows = try TopicListParser.parse(html, pageURL: "/forum1.php?config=hfr.inc&cat=13&page=1&subcat=&owntopic=3").topics
        #expect(rows.contains { $0.readState == .read } && rows.contains { $0.readState == .unread })
        for row in rows {
            let opening = try #require(TopicOpenPolicy.opening(of: row, in: .forum(filter: .favorites)))
            let isRead = row.readState == .read
            #expect(opening.target.page == (isRead ? row.pageCount : row.currentPage))
            #expect(opening.atLastMessage == isRead)
            #expect((opening.target.anchor == nil) == isRead)
        }
    }

    // MARK: From the list to the reader

    @MainActor
    private func navigation(_ source: TopicSource, rows: [TopicSummary]) async -> NavigationModel {
        let data = FakeDataSource()
        data.topicHandler = { _, _ in TopicListPage(topics: rows, navigation: PageNavigation(current: 1, last: 1)) }
        data.favoritesHandler = { _ in FavoritesPage(sections: [favoriteSection(13, rows)]) }
        let model = NavigationModel(dataSource: data, sessionIsLoggedIn: { true })
        model.selectedSource = source
        await model.topicList(for: source).loadIfNeeded()
        return model
    }

    /// The first tap opens at the flag although the list marks the row opened before the reader is built; the next one opens at the
    /// last post (legacy sets `isViewed` after it opened the row, `Favorites.swift:1181-1188` @ 87fe0d1c).
    @MainActor
    @Test func aFavouritesOnlyRowReopensAtItsLastPost() async throws {
        let row = favouriteRow(flagged: true)
        let model = await navigation(.favorites, rows: [row])
        model.selectedTopic = row
        model.topicList(for: .favorites).markOpened(row)
        model.selectedTopic = row // the tap's second write (`reselectOnTap`)
        #expect(try #require(model.reader(for: row)).requested == Self.flag.target)
        model.selectedTopic = nil
        model.selectedTopic = row
        #expect(try #require(model.reader(for: row)).requested == Self.lastPost.target)
    }

    /// Everywhere else what happened since the load changes nothing: « Drapeaux & Favoris » and a category reopen at the flag.
    @MainActor
    @Test(arguments: [TopicSource.flagged, .forum(.forum(13), title: "Discussions")])
    func aRowOpenedSinceTheLoadReopensAtItsFlagInTheOtherLists(source: TopicSource) async throws {
        let row = source == .flagged ? favouriteRow(flagged: true) : forumRow(.unread, flagged: true)
        let model = await navigation(source, rows: [row])
        model.selectedTopic = row
        model.topicList(for: source).markOpened(row)
        #expect(model.topicList(for: source).isMarkedRead(row))
        model.selectedTopic = nil
        model.selectedTopic = row
        #expect(try #require(model.reader(for: row)).requested == Self.flag.target)
    }

    /// A category pushed from Favoris opens its rows by the category rule, not by the favourites under it.
    @MainActor
    @Test func aRowOfACategoryPushedFromFavorisFollowsTheCategoryRule() async throws {
        let row = forumRow(.read, flagged: true)
        let model = await navigation(.flagged, rows: [row])
        model.openedCategory = .forum(.forum(13), title: "Discussions")
        model.selectedTopic = row
        #expect(try #require(model.reader(for: row)).requested == Self.lastPost.target)
    }
}
