import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// #949: a row menu's « Page numéro… » opens the reader's sheet (`ReaderPageSheet`), not a system alert; one change in
/// `TopicPagePrompt` serves the topic lists, Favoris, Messages and the search results.
@MainActor
struct TopicPagePromptTests {
    private static let id = TopicID(category: .forum(13), topic: 4242)

    private static func row(currentPage: Int? = nil) -> TopicSummary {
        TopicSummary(topicID: id, title: "Pizza", path: "/weird", pageCount: 12, currentPage: currentPage)
    }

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
        let row = Self.row(currentPage: 3)
        let pages = TopicPagePrompt.sheetPages(of: row)
        #expect(pages.current == 3)
        #expect(pages.last == 12)
    }

    @Test func aRowWithNoCurrentPageOpensOnPageOne() {
        let row = Self.row()
        #expect(TopicPagePrompt.sheetPages(of: row).current == 1)
    }

    /// A page outside the topic's pages opens nothing (legacy ignores it); a page inside it opens at that page.
    @Test func aChosenPageOpensAtItsTopAndOutOfRangeOpensNothing() throws {
        let row = Self.row()
        let opening = try #require(TopicPagePrompt.opening(for: 7, of: row))
        #expect(opening.target == ReaderTarget(source: .topic(Self.id), page: 7))
        #expect(TopicPagePrompt.opening(for: 13, of: row) == nil)
        #expect(TopicPagePrompt.opening(for: 0, of: row) == nil)
    }
}
