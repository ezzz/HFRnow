import Foundation
import HFRClient
import HFRModels
import HFRNetwork
@testable import SwiftHFR
import Testing

/// A searcher no test here lets answer.
private struct SilentSearcher: TopicSearching {
    func search(_ query: TopicSearchQuery) async throws(TopicSearchError) -> TopicSearchResult { .noMatch }
}

/// #1703: the reader that shows a search match keeps its query and reopens the sheet with it (legacy `searchContext`,
/// `MessagesView.swift:4671-4733, 5566-5574` @ 87fe0d1c).
@MainActor
struct TopicSearchCriteriaTests {
    private let criteria = TopicSearchCriteria(word: "napolitaine", author: "user1")

    private func reader(_ pages: FakeTopicPages = FakeTopicPages()) async -> TopicReaderModel {
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), title: "Sujet", source: pages)
        await reader.onAppear()
        return reader
    }

    private func match(_ message: Int) -> ReaderTarget {
        ReaderTarget(source: .topic(readerTopic), anchor: message, numreponse: message)
    }

    @Test func aMatchOnThePageShownIsKeptByThisReader() async {
        let reader = await reader()
        #expect(reader.searchCriteria == nil)
        #expect(!ReaderSearchFlow.showsShortcut(model: reader), "no search yet: the overflow entry only")
        // `readerPage(page: 1)` holds messages 100 and 101.
        reader.followSearchMatch(match(101), criteria: criteria)
        #expect(reader.scrollRequest?.anchor == 101)
        #expect(reader.searchCriteria == criteria)
        #expect(ReaderSearchFlow.showsShortcut(model: reader))
        let next = TopicSearchCriteria(word: "tomate")
        reader.followSearchMatch(match(100), criteria: next)
        #expect(reader.searchCriteria == next, "a new search replaces the query")
    }

    @Test func aMatchElsewhereIsKeptByTheReaderThatShowsIt() async throws {
        let reader = await reader()
        reader.followSearchMatch(match(301), criteria: criteria)
        let results = try #require(reader.linkedReader)
        #expect(results.searchCriteria == criteria)
        #expect(reader.searchCriteria == nil, "legacy opens an empty sheet from the reader without results (:4686-4692)")
        await results.onAppear()
        #expect(ReaderSearchFlow.showsShortcut(model: results))
        // A page change keeps the query; an open composer hides the shortcut, as the overflow entry.
        await results.goToPage(2)
        #expect(results.searchCriteria == criteria)
        results.composer(.reply, isOpen: true)
        #expect(!ReaderSearchFlow.showsShortcut(model: results))
    }

    @Test func aMatchIgnoredUnderAnotherReaderChangesNoQuery() async throws {
        let reader = await reader()
        reader.follow(match(301))
        reader.followSearchMatch(match(101), criteria: criteria)
        let above = try #require(reader.linkedReader)
        #expect(above.searchCriteria == nil)
        #expect(reader.searchCriteria == nil)
    }

    @Test func theSheetOpensWithTheQueryOnTheOtherField() {
        let empty = TopicSearchModel(topic: readerTopic, searcher: SilentSearcher())
        #expect(empty.word.isEmpty && empty.author.isEmpty && !empty.canSubmit)
        #expect(!empty.opensOnAuthor)
        let kept = TopicSearchModel(topic: readerTopic, searcher: SilentSearcher(), criteria: criteria)
        #expect(kept.word == "napolitaine" && kept.author == "user1")
        #expect(kept.canSubmit)
        #expect(kept.opensOnAuthor)
        let author = TopicSearchModel(topic: readerTopic, searcher: SilentSearcher(), criteria: TopicSearchCriteria(author: "user1"))
        #expect(!author.opensOnAuthor)
    }

    @Test func theQueryKeptIsTheOneSent() {
        let sheet = TopicSearchModel(topic: readerTopic, searcher: SilentSearcher())
        sheet.word = " napolitaine "
        sheet.author = "user1\n"
        #expect(sheet.criteria == criteria)
        // « Effacer » empties the one field.
        sheet.word = ""
        #expect(sheet.criteria == TopicSearchCriteria(author: "user1"))
        #expect(sheet.canSubmit)
    }
}
