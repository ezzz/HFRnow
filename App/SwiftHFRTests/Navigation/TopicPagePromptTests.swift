import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// #949: a row menu's « Page numéro… » opens the reader's sheet (`ReaderPageSheet`), not a system alert; one change in
/// `TopicPagePrompt` serves the topic lists, Favoris, Messages and the search results.
struct TopicPagePromptTests {
    private func source(_ path: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/\(path)")
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The prompt is a sheet of `ReaderPageSheet`: no `.alert` and no text field of its own are left in the row menu file.
    @Test func theRowPromptIsTheReadersSheetNotAnAlert() throws {
        let text = try source("Navigation/TopicRowMenu.swift")
        #expect(!text.contains(".alert("), "TopicRowMenu.swift still asks the page in an alert (#949)")
        #expect(!text.contains("TextField("), "TopicRowMenu.swift has a text field of its own: ReaderPageSheet has it (#949)")
        #expect(text.contains("ReaderPageSheet("), "TopicPagePrompt does not present ReaderPageSheet (#949)")
    }

    /// The sheet opens on the row's suggested page and its last page is the topic's.
    @Test func theSheetOpensOnTheSuggestedPageWithTheTopicsLastPage() {
        let row = TopicSummary(topicID: 4242, title: "Pizza", path: "/weird", pageCount: 12, currentPage: 3)
        let pages = TopicPagePrompt.sheetPages(of: row)
        #expect(pages.current == 3)
        #expect(pages.last == 12)
    }

    @Test func aRowWithNoCurrentPageOpensOnPageOne() {
        let row = TopicSummary(topicID: 4242, title: "Pizza", path: "/weird", pageCount: 12)
        #expect(TopicPagePrompt.sheetPages(of: row).current == 1)
    }

    /// A page chosen in the sheet opens through the same builder as the entry's visibility rule (#1535); out of range opens nothing.
    @Test func aChosenPageOpensAtItsTopAndOutOfRangeOpensNothing() throws {
        let row = TopicSummary(topicID: 4242, title: "Pizza", path: "/weird", pageCount: 12, currentPage: 3)
        let opening = try #require(TopicPagePrompt.opening(for: 7, of: row))
        #expect(opening == TopicQuickActions.page(7, of: row))
        #expect(TopicPagePrompt.opening(for: 13, of: row) == nil)
    }
}
