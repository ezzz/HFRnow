import HFRModels
@testable import SwiftHFR
import Testing

/// The reader's title (#1954): legacy's « x / y » line under it (`toolbarSubtitleText`, `MessagesView.swift:3461-3472` @ 87fe0d1c),
/// and no tap on it.
@MainActor
struct ReaderTitleLineTests {
    private func page(_ current: Int, of max: Int) -> ReaderPage {
        ReaderPage(topicID: nil, title: "Sujet", currentPage: current, maxPage: max, messages: [])
    }

    @Test func theLineIsLegacysPageOverCount() {
        #expect(ReaderTitleLine.subtitle(page: page(1, of: 500)) == "1 / 500")
        #expect(ReaderTitleLine.subtitle(page: page(3, of: 3)) == "3 / 3")
        #expect(ReaderTitleLine.subtitle(page: page(1, of: 1)) == "1 / 1")
    }

    /// #2031: in the filter mode the line is the batch's, whatever the page on screen (`MessagesView.swift:3462-3464`).
    @Test func theFilterModeHasTheBatchsLine() {
        let batch = FilteredPostsResult(
            topic: readerTopic, page: page(5, of: 9), startPage: 3, endPage: 5, maxPage: 9, isFinished: false
        )
        #expect(ReaderTitleLine.subtitle(page: page(1, of: 9), filtered: batch) == batch.subtitle)
        #expect(batch.subtitle == "0 post | 3 à 5")
    }

    @Test func aPageNotLoadedYetCarriesNoLine() {
        #expect(ReaderTitleLine.subtitle(page: nil) == nil)
    }

    /// #2030: the spinner beside the title runs from the start of a load until the page and its pictures are there
    /// (`isWebContentLoading`, `MessagesView.swift:3496-3512, 3679-3680, 5325-5330` @ 87fe0d1c).
    @Test func theSpinnerRunsUntilThePicturesAreThere() async {
        let pages = FakeTopicPages()
        let gate = ReaderGate()
        pages.handler = { target in await gate.wait(); return readerPage(page: target.page) }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), title: "Sujet", source: pages)
        #expect(!reader.isContentLoading)
        let opening = Task { await reader.onAppear(viewer: 1) }
        await gate.untilArrived()
        #expect(reader.isContentLoading)
        await gate.open()
        await opening.value
        reader.documentDidBecomeReady(token: 1)
        #expect(reader.isContentLoading, "the pictures still load")
        reader.documentDidLoad(token: 7)
        #expect(reader.isContentLoading, "another document's report")
        reader.documentDidLoad(token: 1)
        #expect(!reader.isContentLoading)
    }

    @Test func aFailedLoadEndsTheSpinner() async {
        let pages = FakeTopicPages()
        pages.handler = { (_) async throws(ListLoadError) -> ReaderPage in throw .offline }
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic)), title: "Sujet", source: pages)
        await reader.onAppear(viewer: 1)
        #expect(!reader.isContentLoading)
    }

    @Test func theTitleIsAHeaderNeverAButton() {
        #expect(BarTitle.traits.contains(.isHeader))
        #expect(!BarTitle.traits.contains(.isButton))
    }
}
