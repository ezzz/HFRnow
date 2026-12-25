@testable import SwiftHFR
import HFRModels
import SwiftUI
import Testing

@MainActor
struct TopicRowCuesTests {
    private func topic(
        flag: TopicFlag? = nil, flagPath: String? = nil, current: Int? = nil, pages: Int = 1, poll: Bool = false,
        read: TopicReadState = .unread
    ) -> TopicSummary {
        TopicSummary(
            topicID: TopicID(category: .privateMessages, topic: 3_207_033),
            title: "subject",
            path: "/forum2.php?config=hfr.inc&cat=1&post=1",
            pageCount: pages,
            flag: flag,
            flagPath: flagPath ?? (flag == nil ? nil : "/user/delflag.php?topic=1"),
            currentPage: current,
            readState: read,
            isPoll: poll
        )
    }

    @Test("The section header's bare count is spoken as topics")
    func topicCountLabel() {
        #expect(TopicRowCues.topicCountLabel(0) == "0 sujet")
        #expect(TopicRowCues.topicCountLabel(1) == "1 sujet")
        #expect(TopicRowCues.topicCountLabel(12) == "12 sujets")
    }

    @Test("Unread pages: hidden without a flag page or on the last page, else pageCount - currentPage")
    func unreadPages() {
        #expect(TopicRowCues.unreadPages(topic(pages: 5)) == nil)
        #expect(TopicRowCues.unreadPages(topic(flag: .blue, current: 5, pages: 5)) == nil)
        #expect(TopicRowCues.unreadPages(topic(flag: .blue, current: 2, pages: 5)) == 3)
        #expect(TopicRowCues.unreadPages(topic(current: 2, pages: 5)) == nil)
        #expect(TopicRowCues.unreadPages(topic(flag: .blue, current: 0, pages: 5)) == nil)
        // A flag of unknown colour still has its link: the capsule shows, as `hasFlag` says the row is flagged.
        #expect(TopicRowCues.unreadPages(topic(flagPath: "/user/delflag.php?topic=1", current: 2, pages: 5)) == 3)
        #expect(TopicRowCues.unreadPagesLabel(3) == "3 pages non lues")
        #expect(TopicRowCues.unreadPagesLabel(1) == "1 page non lue")
    }

    @Test("Footer: ⚑ cur / max, with the poll mark, only when the flag page is within the topic")
    func pageFooter() {
        #expect(TopicRowCues.pageFooter(topic(flag: .blue, current: 2, pages: 5)) == "⚑ 2 / 5")
        #expect(TopicRowCues.pageFooter(topic(flag: .blue, current: 2, pages: 5, poll: true)) == "⚑ \u{2263} 2 / 5")
        #expect(TopicRowCues.pageFooter(topic(pages: 5)) == nil)
        #expect(TopicRowCues.pageFooter(topic(current: 2, pages: 5)) == nil)
        #expect(TopicRowCues.pageFooter(topic(flagPath: "/user/delflag.php?topic=1", current: 2, pages: 5)) == "⚑ 2 / 5")
        #expect(TopicRowCues.pageFooter(topic(flag: .blue, current: 0, pages: 5)) == nil)
        #expect(TopicRowCues.pageFooter(topic(flag: .blue, current: 9, pages: 5)) == nil)
        #expect(TopicRowCues.pageFooter(topic(flag: .blue, current: 2, pages: 5), showsFlag: false) == nil)
    }

    @Test("A topic read to its end shows ⚑ max / max in a category list, flag or not (`MainWindow.swift:468-470` @ 87fe0d1c, #2053)")
    func readFooter() {
        #expect(TopicRowCues.pageFooter(topic(pages: 237, read: .read)) == "⚑ 237 / 237")
        #expect(TopicRowCues.pageFooter(topic(flag: .blue, current: 12, pages: 237, read: .read)) == "⚑ 237 / 237")
        #expect(TopicRowCues.pageFooter(topic(pages: 3, poll: true, read: .read), showsFlag: false) == "⚑ \u{2263} 3 / 3")
        #expect(TopicRowCues.spokenPageFooter(topic(pages: 237, read: .read)) == "Page 237 sur 237")
    }

    @Test("A favourite without a flag link shows the page its row opens at (`Favorites.swift:1102-1109`, `Favorite.m:163-199`, #2053)")
    func favouriteFooter() {
        #expect(TopicRowCues.pageFooter(topic(current: 5, pages: 5, read: .unknown)) == "⚑ 5 / 5")
        #expect(TopicRowCues.pageFooter(topic(pages: 5, read: .unknown)) == nil)
    }

    @Test("Accent per flag; the super favourite wins; the selected row keeps it (#1073)")
    func accent() {
        #expect(TopicRowCues.accent(flag: .yellow, isSuperFavorite: false) == .yellowFlag)
        #expect(TopicRowCues.accent(flag: .blue, isSuperFavorite: false) == .blueFlag)
        #expect(TopicRowCues.accent(flag: .red, isSuperFavorite: false) == .redFlag)
        #expect(TopicRowCues.accent(flag: nil, isSuperFavorite: false) == nil)
        #expect(TopicRowCues.accent(flag: .blue, isSuperFavorite: true) == .superFavorite)
    }

    @Test("The pill stops 4 pt short of the block edge, 4 pt above and below a flagged row's content, 6 above a super favourite's (#803)")
    func pillOverflow() {
        let regular = ListDensity.regular.rowInsets
        #expect(RowTint.overflow(isSuperFavorite: false, insets: regular) == EdgeInsets(top: 4, leading: 14, bottom: 4, trailing: 14))
        #expect(RowTint.overflow(isSuperFavorite: true, insets: regular) == EdgeInsets(top: 6, leading: 14, bottom: 4, trailing: 14))
        #expect(RowTint.cornerRadius == 12)
    }

    @Test("A narrow row inset keeps the 4 pt gap to the block edge, and the vertical reach never passes the cell (#803, #804)")
    func pillGapSurvivesNarrowInsets() {
        let narrow = EdgeInsets(top: 3, leading: 7, bottom: 3, trailing: 7)
        let edge = RowTint.overflow(isSuperFavorite: true, insets: narrow)
        #expect(edge == EdgeInsets(top: 3, leading: 3, bottom: 3, trailing: 3))
        #expect(narrow.leading - edge.leading == RowTint.edgeGap)
        #expect(RowTint.overflow(isSuperFavorite: false, insets: EdgeInsets()) == EdgeInsets())
    }

    @Test("Favoris tints only the super favourite, as legacy; the category lists tint every flagged row (#803)")
    func favorisPillsOnlySuperFavorites() {
        let flagged = topic(flag: .blue)
        #expect(TopicListView.rowTint(topic: flagged, isSuperFavorite: false, flagPills: false) == nil)
        #expect(TopicListView.rowTint(topic: flagged, isSuperFavorite: true, flagPills: false) != nil)
        #expect(TopicListView.rowTint(topic: flagged, isSuperFavorite: false) != nil)
    }

    @Test("Favoris and Drapeaux, legacy's one Favoris view, pill no flag; categories do (#803)")
    func flagPillsBySource() {
        #expect(!TopicListView.flagPills(for: .favorites))
        #expect(!TopicListView.flagPills(for: .flagged))
        #expect(TopicListView.flagPills(for: .forum(.forum(13), title: "Discussions")))
    }

    @Test("The accent weight: quieter for a flag, full for the super favourite")
    func rowTintWeight() throws {
        let flagged = try #require(TopicListView.rowTint(topic: topic(flag: .blue), isSuperFavorite: false))
        #expect(flagged.weight < 1)
        let sup = try #require(TopicListView.rowTint(topic: topic(), isSuperFavorite: true))
        #expect(sup.weight == 1)
        // A flag removal HFR confirmed hides the icon, the capsule and the footer: the tint goes too.
        #expect(TopicListView.rowTint(topic: topic(flag: .blue), showsFlag: false, isSuperFavorite: false) == nil)
    }

    @Test("A clickable section title keeps the category name as its label and says the action as a hint (#769)")
    func sectionTitleSpeech() {
        for title in ["Hardware", "Discussions"] {
            let speech = TopicRowCues.sectionTitleSpeech(title)
            #expect(speech.label == title)
            #expect(speech.hint == "Ouvrir le forum")
        }
        #expect(TopicRowCues.sectionTitleSpeech("Hardware").label != TopicRowCues.sectionTitleSpeech("Discussions").label)
    }
}
