import Foundation
import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing

/// #1716: a forum search result reads as legacy's row (`ForumSearchTopicRow`, `ForumSearchView.swift:288-360` @ 87fe0d1c).
@MainActor
struct SearchResultRowTests {
    /// 2026-11-06 20:00 UTC.
    nonisolated private static let now = Date(timeIntervalSince1970: 1_793_995_200)

    private static func result(
        snippet: String? = "Tiens pour recentrer\n sur la  pizza [...]", pages: Int = 6073,
        lastPost: LastPost? = LastPost(author: "user4", path: "/l", date: Self.now.addingTimeInterval(-3 * 3600)),
        readState: TopicReadState = .unread
    ) -> TopicSummary {
        TopicSummary(
            topicID: TopicID(category: .forum(13), topic: 32_554), title: "Lyon", path: "/t", pageCount: pages, lastPost: lastPost,
            starterOrInterlocutors: "user3", readState: readState,
            searchHit: snippet.map { SearchHit(postPath: "/forum2.php?numreponse=75456630", snippet: $0) }
        )
    }

    @Test func aResultCarriesTheCaptionTheExcerptAndThePageCount() {
        let lines = SearchResultLines(Self.result(), isOpened: false, now: Self.now)
        #expect(SearchResultLines.caption == "Dernier message correspondant")
        #expect(lines.snippet == "Tiens pour recentrer sur la pizza [...]")
        #expect(lines.info.trailing == "6073 pages")
        #expect(SearchResultLines(Self.result(pages: 1), isOpened: false).info.trailing == "1 page")
    }

    @Test(arguments: [nil, "", " \n "] as [String?])
    func withoutAnExcerptThereIsNoCaption(snippet: String?) {
        #expect(SearchResultLines(Self.result(snippet: snippet), isOpened: false).snippet == nil)
    }

    @Test func theFooterSaysWhoPostedLastAndWhen() {
        #expect(SearchResultLines(Self.result(), isOpened: false, now: Self.now).info.leading == "user4 - il y a 3 h")
        let undated = Self.result(lastPost: LastPost(author: "user4", path: "/l"))
        #expect(SearchResultLines(undated, isOpened: false).info.leading == "user4")
        #expect(SearchResultLines(Self.result(lastPost: nil), isOpened: false).info.leading == nil, "never the starter instead")
    }

    @Test func aResultReadOrOpenedReadsAsVisited() {
        #expect(!SearchResultLines(Self.result(), isOpened: false).isVisited)
        #expect(SearchResultLines(Self.result(), isOpened: true).isVisited)
        #expect(SearchResultLines(Self.result(readState: .read), isOpened: false).isVisited)
    }

    @Test func openingAResultMarksItsRow() async {
        let search = ForumSearchModel(source: FakeSearchSource())
        search.text = "pizza"
        await search.search()
        let (topic, other) = (topicSummary(10), topicSummary(20))
        #expect(!search.isOpened(topic))
        search.selected = topic
        #expect(search.isOpened(topic) && !search.isOpened(other))
        // Back to the list, then a new search: still visited, as legacy's `visitedURLs`.
        search.selected = nil
        await search.search()
        #expect(search.isOpened(topic))
        // A row menu's entry opens it too.
        if let target = ForumSearchModel.target(of: other) { search.open(other, at: TopicOpening(target: target)) }
        #expect(search.isOpened(other))
    }

    /// The row laid out: with the excerpt it is taller than without, by the caption and the excerpt.
    @Test func theCaptionAndTheExcerptAreDrawn() {
        func height(_ topic: TopicSummary) -> CGFloat {
            UIHostingController(rootView: SearchResultRow(topic: topic) {}).sizeThatFits(in: CGSize(width: 370, height: 2_000)).height
        }
        let bare = height(Self.result(snippet: nil))
        let short = height(Self.result(snippet: "pizza"))
        #expect(bare > 0)
        #expect(short > bare + 20, "a caption line and an excerpt line")
    }
}
