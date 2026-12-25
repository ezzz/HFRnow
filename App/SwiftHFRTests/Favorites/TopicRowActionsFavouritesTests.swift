import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// « Lu » on the flags and favourites rows (#1685, #2053), apart from `TopicRowActionsTests` so that file stays under its length limits.
extension TopicRowActionsTests {
    /// A flags or favourites row as the parser gives it (`.unknown`, LOT-024) whose flag is `behind` pages before the end of the
    /// topic: it is bold (its flag link) and, when behind, draws the pages-behind capsule.
    private func favouriteRow(_ number: Int, behind: Int) -> TopicSummary {
        var topic = flaggedTopic(number, pages: 5)
        topic.flagPath = "/user/delflag.php?topic=\(number)"
        topic.currentPage = 5 - behind
        return topic
    }

    /// Every favourites row, bold or not (`Favorites.swift:1143-1149, 1189-1197` @ 87fe0d1c, #2053).
    @Test(arguments: [TopicSource.flagged, TopicSource.favorites])
    func luIsOfferedOnEveryFavouritesRow(source: TopicSource) async {
        let unread = favouriteRow(1, behind: 2), caughtUp = favouriteRow(2, behind: 0)
        var viewed = favouriteRow(3, behind: 0)
        viewed.flagPath = nil
        let (model, _) = await favoritesList([unread, caughtUp, viewed], source: source)
        for row in [unread, caughtUp, viewed] { #expect(model.canMarkRead(row) && model.canRemoveFlag(row), "\(row.title)") }
        model.markOpened(unread)
        #expect(model.canMarkRead(unread), "opened, the row still offers it")
    }

    /// Legacy `markTopicAsRead` (`Favorites.swift:924-942` @ 87fe0d1c, #2053): the row leaves at once, before the answer.
    @Test(arguments: [TopicSource.flagged, TopicSource.favorites])
    func luTakesTheRowOutAtOnceUntilTheNextLoad(source: TopicSource) async {
        let writer = FakeFlagWriter()
        let row = favouriteRow(1, behind: 2)
        let (model, _) = await favoritesList([row, favouriteRow(2, behind: 3)], writer: writer, source: source)
        let request = model.markRead(row)
        #expect(titles(model) == ["Sujet 2"])
        #expect(!model.canMarkRead(row) && model.markRead(row) == nil, "gone, it is not asked twice")
        #expect(model.isMarkedRead(row), "« Favoris uniquement » would reopen it at its last post (`TopicOpenPolicy`)")
        await request?.value
        #expect(writer.removed.isEmpty && writer.added.isEmpty)
        await model.refresh()
        #expect(titles(model) == ["Sujet 1", "Sujet 2"], "HFR's own list again")
        #expect(!model.isMarkedRead(row) && model.canMarkRead(row))
    }

    /// A reload that left before « Lu » brings HFR's page from before it: the row must not come back (LESSONS 57).
    @Test(.timeLimit(.minutes(1))) func aLoadThatStartedBeforeALuKeepsTheRowOut() async {
        let row = favouriteRow(1, behind: 2)
        let (model, data) = await favoritesList([row])
        let gate = AsyncGate()
        data.favoritesHandler = { _ in
            await gate.wait()
            return FavoritesPage(sections: [favoriteSection(13, [row])])
        }
        let reload = Task { await model.refresh() }
        while !model.loader.isLoading { await Task.yield() }
        model.markRead(row)
        await gate.open()
        await reload.value
        #expect(titles(model).isEmpty)
        await model.refresh()
        #expect(titles(model) == ["Sujet 1"])
    }

    /// The open topic's row goes, its reader stays: beside the list (iPad), the « none » a list may write for the row it lost is not
    /// taken; in a stack it is the way back.
    @Test func theOpenTopicStaysOpenWhenLuTakesItsRow() async throws {
        var row = favouriteRow(1, behind: 2)
        row.flagPath = "/forum2.php?config=hfr.inc&cat=13&post=1&page=3#t9"
        let opened = row, other = favouriteRow(2, behind: 1)
        let data = FakeDataSource()
        data.favoritesHandler = { _ in FavoritesPage(sections: [favoriteSection(13, [opened, other])]) }
        let navigation = NavigationModel(
            dataSource: data, sessionIsLoggedIn: { true }, startupSource: .flagged, favorites: favoritesOptions()
        )
        let model = navigation.topicList(for: .flagged)
        await model.loadIfNeeded()
        navigation.selectedTopic = row
        let reader = try #require(navigation.reader(for: row))
        #expect(!model.keepsSelection(row, over: nil, inStack: false), "its row is there: none is a real choice")
        model.markRead(row)
        #expect(model.displayedGroups.flatMap(\.topics) == [other])
        #expect(navigation.selectedTopic == row && navigation.selectedHasReader)
        #expect(navigation.reader(for: row) === reader)
        #expect(model.keepsSelection(row, over: nil, inStack: false))
        #expect(!model.keepsSelection(row, over: nil, inStack: true))
        #expect(!model.keepsSelection(row, over: other, inStack: false), "another row was chosen")
        #expect(!model.keepsSelection(nil, over: nil, inStack: false))
    }

    /// Legacy's Favoris rows always have it (`Favorites.swift:1130` @ 87fe0d1c); a forum row HFR gave as read has none
    /// (`MainWindow.swift:733`, #2053).
    @Test func theCapsuleIsDrawnUnlessTheRowLostItsFlagOrWasRead() {
        let topic = favouriteRow(1, behind: 2)
        #expect(TopicRowCues.unreadBadge(topic, showsFlag: true) == 2)
        #expect(TopicRowCues.unreadBadge(topic, showsFlag: false) == nil)
        var forum = topic
        forum.readState = .unread
        #expect(TopicRowCues.unreadBadge(forum, showsFlag: true) == 2)
        forum.readState = .read
        #expect(TopicRowCues.unreadBadge(forum, showsFlag: true) == nil)
    }

    // MARK: Opened rows read as visited (#1711)

    /// Legacy `isVisited` (`Favorites.swift:1091-1094` @ 87fe0d1c): a favourites row is bold while it has pages behind its flag and
    /// regular without a flag link (`Favorite.m:163-172`), marked « Lu » or opened.
    @Test func aFavouritesRowIsBoldWhileItHasItsFlagLinkUntilMarked() {
        let unread = favouriteRow(1, behind: 2)
        #expect(LegacyTopicRowView.isBold(unread, markedRead: false))
        #expect(!LegacyTopicRowView.isBold(unread, markedRead: true))
        #expect(LegacyTopicRowView.isBold(favouriteRow(2, behind: 0), markedRead: false), "caught up, still bold as legacy")
        var noLink = favouriteRow(5, behind: 2)
        noLink.flagPath = nil
        #expect(!LegacyTopicRowView.isBold(noLink, markedRead: false))
        #expect(!LegacyTopicRowView.isBold(flaggedTopic(3, read: .read), markedRead: false))
        #expect(LegacyTopicRowView.isBold(flaggedTopic(4, read: .unread), markedRead: false))
        #expect(!LegacyTopicRowView.isBold(flaggedTopic(4, read: .unread), markedRead: true))
    }

    @Test(arguments: [TopicSource.flagged, TopicSource.favorites])
    func openingAnUnreadRowMarksItLikeLuUntilTheNextLoad(source: TopicSource) async {
        let writer = FakeFlagWriter()
        let opened = favouriteRow(1, behind: 2)
        let other = favouriteRow(2, behind: 3)
        let (model, _) = await favoritesList([opened, other], writer: writer, source: source)
        model.markOpened(opened)
        #expect(model.isMarkedRead(opened) && !model.isMarkedRead(other))
        #expect(!LegacyTopicRowView.isBold(opened, markedRead: model.isMarkedRead(opened)))
        #expect(LegacyTopicRowView.isBold(other, markedRead: model.isMarkedRead(other)), "another row stays bold, selected or not")
        #expect(writer.removed.isEmpty && writer.added.isEmpty, "opening sends nothing to HFR")
        await model.refresh()
        #expect(!model.isMarkedRead(opened))
    }

    @Test func openingARowWithNothingToClearMarksNothing() async {
        var plain = favouriteRow(1, behind: 0)
        plain.flagPath = nil
        let (model, _) = await favoritesList([plain])
        model.markOpened(plain)
        #expect(!model.isMarkedRead(plain))
    }

    /// #1827: a favourite flagged on its last page is bold and says « Non lu »: one rule.
    @Test func aCaughtUpFavouriteIsBoldAndAnnouncedUnread() {
        let caughtUp = favouriteRow(1, behind: 0)
        let behind = favouriteRow(2, behind: 2)
        var viewed = favouriteRow(5, behind: 0)
        viewed.flagPath = nil
        #expect(LegacyTopicRowView.isBold(caughtUp, markedRead: false) && TopicRowCues.announcesUnread(caughtUp, markedRead: false))
        #expect(!TopicRowCues.announcesUnread(caughtUp, markedRead: true))
        #expect(!LegacyTopicRowView.isBold(viewed, markedRead: false) && !TopicRowCues.announcesUnread(viewed, markedRead: false))
        #expect(TopicRowCues.announcesUnread(behind, markedRead: false) && !TopicRowCues.announcesUnread(behind, markedRead: true))
        #expect(TopicRowCues.announcesUnread(flaggedTopic(3, read: .unread), markedRead: false))
        #expect(!TopicRowCues.announcesUnread(flaggedTopic(4, read: .read), markedRead: false))
    }
}
