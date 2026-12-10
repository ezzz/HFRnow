import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// #1710: the Bookmarks and Alertes Qualitay rows offer legacy's `.generic` menu as it is (operator, 2026-12-09;
/// `BookmarksPlusView.swift:139-149, 189-203`, `AQPlusView.swift:370-380, 401-416` @ 87fe0d1c): the five entries in legacy
/// order; « Première page », « Dernière page » and « Dernière réponse » reopen the row's own page (at the message the link names),
/// « Page numéro… » goes to 1 to the row's page count (a bookmark's is 1, an alert's the page of its link), « Copier le lien »
/// copies the message link.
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

    private static let five = ["first", "last", "reply", "page", "copy"]

    @Test func aBookmarkRowOffersTheFiveLegacyEntries() throws {
        let summary = BookmarkList.summary(of: sampleBookmark())
        #expect(kinds(TopicQuickActions.menu(of: summary, in: .plusList)) == Self.five)
        #expect(summary.topicID == TopicID(category: .forum(13), topic: 96_827))
    }

    /// Legacy's first and last page are the row's link (`aURL`, `aURLOfLastPage`), the last reply that page too (the link's
    /// anchor wins over legacy's bottom scroll): the page of the message, at the message, never page 1 of the topic.
    @Test func theThreeOpeningEntriesReopenTheRowsOwnPage() throws {
        let saved = sampleBookmark()
        let entries = TopicQuickActions.menu(of: BookmarkList.summary(of: saved), in: .plusList)
        let own = try #require(BookmarkList.target(of: saved))
        #expect(entries[0] == .firstPage(TopicOpening(target: own)))
        #expect(entries[1] == .lastPage(TopicOpening(target: own)))
        #expect(entries[2] == .lastReply(TopicOpening(target: own)))
        #expect(own.numreponse == saved.numreponse, "at the message, not page 1")
    }

    @Test func theLinkCopiedIsTheMessageLink() throws {
        let summary = BookmarkList.summary(of: sampleBookmark())
        let link = try #require(TopicQuickActions.link(of: summary))
        #expect(link.absoluteString == Self.messageLink)
    }

    /// Legacy `maxTopicPage = 1` for a bookmark: the picker accepts page 1 only.
    @Test func aBookmarksPagePickerAcceptsPageOneOnly() {
        let summary = BookmarkList.summary(of: sampleBookmark())
        #expect(TopicQuickActions.page(1, of: summary) != nil)
        #expect(TopicQuickActions.page(2, of: summary) == nil)
    }

    @Test func anAlertRowOffersTheFiveEntriesToo() throws {
        let row = try alertRow(link: Self.messageLink)
        #expect(kinds(TopicQuickActions.menu(of: row.summary, in: .plusList)) == Self.five)
        #expect(row.summary.topicID == TopicID(category: .forum(13), topic: 96_827))
    }

    /// Legacy `maxTopicPage` of an alert is the page its link names: « Page numéro… » reaches pages 1 to that page.
    @Test func anAlertsPagePickerGoesUpToTheLinksPage() throws {
        let row = try alertRow(link: "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=96827&page=4078&numreponse=0")
        let summary = row.summary
        #expect(summary.pageCount == 4078 && summary.currentPage == 4078)
        #expect(kinds(TopicQuickActions.menu(of: summary, in: .plusList)) == Self.five)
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

/// « Page numéro… » is in both menus, so both lists must present its prompt: without it the entry shows and does nothing (#1710).
struct PlusListPagePromptSourceTests {
    @Test(arguments: ["MPStorage/BookmarksView.swift", "QualityAlerts/QualityAlertsView.swift"])
    func eachListPresentsThePagePromptItsMenuAsksFor(file: String) throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR").appending(path: file)
        let source = try String(contentsOf: url, encoding: .utf8)
        #expect(source.contains(".modifier(TopicPagePrompt(topic: $pagePrompt"))
        #expect(source.contains("askPage: { pagePrompt = $0 }"))
    }
}
