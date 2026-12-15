import HFRModels
@testable import SwiftHFR
import Testing

/// The reader's title (#1831): legacy's « Page x / y » line under it and a tap that opens the page sheet.
@MainActor
struct ReaderTitleLineTests {
    private func page(_ current: Int, of max: Int) -> ReaderPage {
        ReaderPage(topicID: nil, title: "Sujet", currentPage: current, maxPage: max, messages: [])
    }

    @Test func aTopicOfSeveralPagesCarriesTheLegacyPageLine() {
        #expect(ReaderTitleLine.subtitle(page: page(1, of: 500)) == "Page 1 / 500")
        #expect(ReaderTitleLine.subtitle(page: page(3, of: 3)) == "Page 3 / 3")
    }

    @Test func aSinglePageAndAPageNotLoadedYetCarryNoLine() {
        #expect(ReaderTitleLine.subtitle(page: page(1, of: 1)) == nil)
        #expect(ReaderTitleLine.subtitle(page: nil) == nil)
    }

    @Test func theTitleOpensThePageSheetOnlyWhenThereIsAPageToChooseAndTheComposerIsClosed() {
        #expect(ReaderTitleLine.offersPageChoice(page: page(2, of: 4), allowed: true))
        #expect(!ReaderTitleLine.offersPageChoice(page: page(2, of: 4), allowed: false), "a composer open over the page")
        #expect(!ReaderTitleLine.offersPageChoice(page: page(1, of: 1), allowed: true))
        #expect(!ReaderTitleLine.offersPageChoice(page: nil, allowed: true))
    }

    @Test func aTitleWithAnActionIsAHeaderAndAButtonAndOneWithoutStaysAHeaderOnly() {
        #expect(BarTitle.actionTraits.contains(.isHeader) && BarTitle.actionTraits.contains(.isButton))
        #expect(!BarTitle.traits.contains(.isButton))
    }
}
