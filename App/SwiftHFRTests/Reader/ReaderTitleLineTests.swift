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

    @Test func aPageNotLoadedYetCarriesNoLine() {
        #expect(ReaderTitleLine.subtitle(page: nil) == nil)
    }

    @Test func theTitleIsAHeaderNeverAButton() {
        #expect(BarTitle.traits.contains(.isHeader))
        #expect(!BarTitle.traits.contains(.isButton))
    }
}
