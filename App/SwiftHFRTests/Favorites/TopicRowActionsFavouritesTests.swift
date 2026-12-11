import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// « Lu » on the flags and favourites rows (#1685), apart from `TopicRowActionsTests` so that file stays under its length limits.
extension TopicRowActionsTests {
    /// A flags or favourites row as the parser gives it (`.unknown`, LOT-024) whose flag is `behind` pages before the end of the
    /// topic: it is bold (its flag link) and, when behind, draws the pages-behind capsule.
    private func favouriteRow(_ number: Int, behind: Int) -> TopicSummary {
        var topic = flaggedTopic(number, pages: 5)
        topic.flagPath = "/user/delflag.php?topic=\(number)"
        topic.currentPage = 5 - behind
        return topic
    }

    /// #1685: « Lu » was never offered in Favoris, whose rows carry no `sujetCase1` marker.
    @Test(arguments: [TopicSource.flagged, TopicSource.favorites])
    func luIsOfferedOnEveryFlaggedFavouritesRowShownBold(source: TopicSource) async {
        let unread = favouriteRow(1, behind: 2)
        let caughtUp = favouriteRow(2, behind: 0)
        let (model, _) = await favoritesList([unread, caughtUp], source: source)
        #expect(model.canMarkRead(unread))
        #expect(model.canMarkRead(caughtUp), "a caught-up row is bold too (#1711): « Lu » must clear it")
        model.markRead(caughtUp)
        #expect(!LegacyTopicRowView.isBold(caughtUp, markedRead: model.isMarkedRead(caughtUp)))
        #expect(model.canRemoveFlag(unread) && model.canRemoveFlag(caughtUp))
    }

    @Test func luClearsAFavouritesRowSendsNothingAndLastsUntilTheNextLoad() async {
        let writer = FakeFlagWriter()
        let unread = favouriteRow(1, behind: 2)
        let (model, _) = await favoritesList([unread, favouriteRow(2, behind: 3)], writer: writer)
        #expect(TopicRowCues.unreadBadge(unread, showsFlag: model.hasFlag(unread), markedRead: model.isMarkedRead(unread)) == 2)
        model.markRead(unread)
        #expect(model.isMarkedRead(unread))
        #expect(TopicRowCues.unreadBadge(unread, showsFlag: model.hasFlag(unread), markedRead: model.isMarkedRead(unread)) == nil)
        #expect(!model.canMarkRead(unread), "a row already marked is not offered « Lu » again")
        #expect(model.canMarkRead(favouriteRow(2, behind: 3)))
        #expect(writer.removed.isEmpty && writer.added.isEmpty)
        #expect(Set(titles(model)) == ["Sujet 1", "Sujet 2"], "the row stays until the next load (GAP-034)")
        await model.refresh()
        #expect(!model.isMarkedRead(unread) && model.canMarkRead(unread))
    }

    @Test func theCapsuleIsDrawnUnlessTheRowIsMarkedReadOrLosesItsFlag() {
        let topic = favouriteRow(1, behind: 2)
        #expect(TopicRowCues.unreadBadge(topic, showsFlag: true, markedRead: false) == 2)
        #expect(TopicRowCues.unreadBadge(topic, showsFlag: true, markedRead: true) == nil)
        #expect(TopicRowCues.unreadBadge(topic, showsFlag: false, markedRead: false) == nil)
        // A forum row (read marker known) keeps its capsule when marked « Lu », as legacy.
        var forum = topic
        forum.readState = .unread
        #expect(TopicRowCues.unreadBadge(forum, showsFlag: true, markedRead: true) == 2)
    }

    /// A forum list's rows are unread by their marker only: pages behind a flag do not make a `.read` or `.unknown` row unread there.
    @Test func aForumRowIsUnreadByItsMarkerOnly() async {
        let marked = flaggedTopic(1, read: .unread)
        var behind = favouriteRow(2, behind: 2)
        behind.readState = .read
        var unknown = favouriteRow(3, behind: 2)
        unknown.readState = .unknown
        let (model, _) = await forumList([marked, behind, unknown])
        #expect(model.canMarkRead(marked))
        #expect(!model.canMarkRead(behind) && !model.canMarkRead(unknown))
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

    /// #1827: a favourite flagged on its last page is bold, says « Non lu » and is kept by « Non lus »: one rule.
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
