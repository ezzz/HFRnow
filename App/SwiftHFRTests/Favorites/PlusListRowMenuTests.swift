import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// #1710: the Bookmarks and Alertes Qualitay rows offer the shared quick-action menu (legacy `.generic`, `BookmarksPlusView.swift:189-203`,
/// `AQPlusView.swift:401-416` @ 87fe0d1c). Their row knows no page count and no last post (legacy faked one page), so only
/// « Première page » and « Copier le lien » can run, and « Page numéro… » when the alert's message is beyond page 1 (legacy
/// `curTopicPage = maxTopicPage = page`, `AQPlusView.swift:370-380`); an entry that cannot is left out (#1162).
@MainActor
struct PlusListRowMenuTests {
    private static let messageLink = "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=96827&numreponse=59533822#t59533822"

    private func kinds(_ entries: [TopicRowMenuEntry]) -> [String] {
        entries.map {
            switch $0 {
            case .searchMatch: "match"
            case .firstPage: "first"
            case .lastPage: "last"
            case .lastReply: "reply"
            case .pagePrompt: "page"
            case .copyLink: "copy"
            }
        }
    }

    private func alertRow(link: String) throws -> QualityAlertsModel.Row {
        let url = try #require(URL(string: link))
        let item = AQFeedItem(topicTitle: "Sujet", title: "Alerte", comment: "", initiator: "membre", publishedAt: nil, link: url)
        return QualityAlertsModel.Row(item: item, isNew: false, target: ReaderTarget(link: link))
    }

    @Test func aBookmarkRowOffersFirstPageAndCopyLinkOnly() throws {
        let summary = BookmarkList.summary(of: sampleBookmark())
        #expect(kinds(TopicQuickActions.menu(of: summary, in: .plusList)) == ["first", "copy"])
        #expect(summary.topicID == TopicID(category: .forum(13), topic: 96_827))
    }

    @Test func aBookmarksFirstPageIsThePageOneOfItsTopicAndItsLinkIsTheMessages() throws {
        let summary = BookmarkList.summary(of: sampleBookmark())
        let id = try #require(summary.topicID)
        #expect(TopicQuickActions.firstPage(of: summary) == TopicOpening(target: ReaderTarget(source: .topic(id), page: 1)))
        let link = try #require(TopicQuickActions.link(of: summary))
        #expect(link.absoluteString == Self.messageLink)
    }

    @Test func anAlertRowOffersTheSameTwoEntries() throws {
        let row = try alertRow(link: Self.messageLink)
        #expect(kinds(TopicQuickActions.menu(of: row.summary, in: .plusList)) == ["first", "copy"])
        #expect(row.summary.topicID == TopicID(category: .forum(13), topic: 96_827))
    }

    /// Legacy `maxTopicPage` of an alert is the page its link names: « Page numéro… » reaches pages 1 to that page.
    @Test func anAlertBeyondPageOneOffersThePagePromptUpToItsPage() throws {
        let row = try alertRow(link: "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=96827&page=4078&numreponse=0")
        let summary = row.summary
        #expect(summary.pageCount == 4078 && summary.currentPage == 4078)
        #expect(kinds(TopicQuickActions.menu(of: summary, in: .plusList)) == ["first", "page", "copy"])
        #expect(TopicQuickActions.page(4078, of: summary) != nil)
        #expect(TopicQuickActions.page(4079, of: summary) == nil)
    }

    @Test func aLinkNamesItsPageByQueryOrByCanonicalPathElseOne() throws {
        let query = try #require(URL(string: "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=5&page=7"))
        let canonical = try #require(URL(string: "https://forum.hardware.fr/hfr/Discussions/Sujet-exemple-sujet_5_9.htm"))
        let none = try #require(URL(string: "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=5&numreponse=3"))
        #expect(PlusListRow.page(of: query) == 7)
        #expect(PlusListRow.page(of: canonical) == 9)
        #expect(PlusListRow.page(of: none) == 1)
    }

    /// An alert whose link is no topic link of the forum has nothing to open and nothing to copy: no menu entry (not dimmed).
    @Test func anAlertRowWithoutAForumLinkOffersNothing() throws {
        let row = try alertRow(link: "https://example.invalid/page")
        #expect(row.target == nil)
        #expect(TopicQuickActions.menu(of: row.summary, in: .plusList).isEmpty)
    }

    /// The other lists keep their entries: the new context changes only the Plus rows.
    @Test func aTopicListRowStillOffersTheFiveEntries() {
        let topic = TopicSummary(
            topicID: TopicID(category: .forum(13), topic: 5), title: "Sujet", path: "/forum2.php?config=hfr.inc&cat=13&post=5", pageCount: 4
        )
        #expect(kinds(TopicQuickActions.menu(of: topic, in: .topicList(.favorites))) == ["first", "last", "reply", "page", "copy"])
    }
}
