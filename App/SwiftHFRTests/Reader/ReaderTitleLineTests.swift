import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// The reader's title (#1831): legacy's « Page x / y » line under it, a tap that opens the page sheet, and the page bubble that the
/// iPhone Duo has on by default (operator, 2026-12-09).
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

    /// The default depends on the device class; the user's own choice, either way, always wins.
    @Test(arguments: [PhoneDisplayKind.duoCover, .duoInner])
    func theBubbleIsOnByDefaultOnTheDuoAndTheUserCanTurnItOff(kind: PhoneDisplayKind) {
        let store = InMemorySettingsStore()
        let settings = ExperimentalSettings(store: store)
        #expect(PageBubbleOption.isOn(settings, on: kind))
        #expect(!PageBubbleOption.isOn(settings, on: .other))
        #expect(PageBubbleOption.isOn(nil, on: kind), "no environment (previews): the default of the device class")
        settings.set(.pageBubble, isOn: false)
        #expect(!PageBubbleOption.isOn(settings, on: kind))
        #expect(store.rawValue(forKey: "experimental.pageBubble") == .bool(false))
        #expect(!PageBubbleOption.isOn(ExperimentalSettings(store: store), on: kind), "the choice survives a relaunch")
    }

    @Test func elsewhereTheBubbleStaysOffByDefaultAndTheOtherOptionsOnTheDuoToo() {
        let settings = ExperimentalSettings(store: InMemorySettingsStore())
        #expect(!PageBubbleOption.isOn(settings, on: .other))
        for feature in ExperimentalFeature.allCases where feature != .pageBubble {
            #expect(!settings.isOn(feature, on: .duoInner), "\(feature)")
        }
        settings.set(.pageBubble, isOn: true)
        #expect(PageBubbleOption.isOn(settings, on: .other))
    }
}
