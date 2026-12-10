import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// « Lu » on the flags and favourites rows (#1685), apart from `TopicRowActionsTests` so that file stays under its length limits.
extension TopicRowActionsTests {
    /// A flags or favourites row as the parser gives it (`.unknown`, LOT-024) whose flag is `behind` pages before the end of the
    /// topic: its flag link is its unread mark (`FavoritesPresentation.isUnread`).
    private func favouriteRow(_ number: Int, behind: Int) -> TopicSummary {
        var topic = flaggedTopic(number, pages: 5)
        topic.flagPath = "/user/delflag.php?topic=\(number)"
        topic.currentPage = 5 - behind
        return topic
    }

    /// #1685: « Lu » was never offered in Favoris, whose rows carry no `sujetCase1` marker.
    @Test(arguments: [TopicSource.flagged, TopicSource.favorites])
    func luIsOfferedOnAFavouritesRowWithAFlagLinkOnly(source: TopicSource) async {
        let unread = favouriteRow(1, behind: 2)
        let lastPage = favouriteRow(2, behind: 0)
        var viewed = favouriteRow(3, behind: 0)
        viewed.flagPath = nil
        let (model, _) = await favoritesList([unread, lastPage, viewed], source: source)
        #expect(model.canMarkRead(unread))
        #expect(model.canMarkRead(lastPage), "bold on its last page (#1827): « Lu » makes it regular")
        #expect(!model.canMarkRead(viewed), "no flag link: viewed, as legacy")
        #expect(model.canRemoveFlag(unread) && model.canRemoveFlag(lastPage))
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
}
