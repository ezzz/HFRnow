import HFRStorage
@testable import SwiftHFR
import Testing

/// The « N / M » page bubble of Réglages › Expérimental › « Pastille de page » (#1690): off by default, listed under Messages, its
/// switch read through `ExperimentalSettings`. What the bar does with it is in `ReaderBottomBarTests`.
@MainActor
struct PageBubbleTests {
    @Test func theOptionIsOffByDefaultAndListedUnderMessages() {
        let settings = ExperimentalSettings(store: InMemorySettingsStore())
        #expect(ExperimentalFeature.pageBubble.theme == .messages)
        #expect(ExperimentalFeature.pageBubble.issue == 1690)
        #expect(!PageBubbleOption.isOn(settings))
        #expect(!PageBubbleOption.isOn(nil), "previews and hosted tests without the environment get the default: no bubble")
    }

    @Test func switchingItOnBringsTheBubbleBackAndKeepsItsKey() {
        let store = InMemorySettingsStore()
        let settings = ExperimentalSettings(store: store)
        settings.set(.pageBubble, isOn: true)
        #expect(PageBubbleOption.isOn(settings))
        #expect(store.rawValue(forKey: "experimental.pageBubble") == .bool(true))
        #expect(PageBubbleOption.isOn(ExperimentalSettings(store: store)))
        settings.set(.pageBubble, isOn: false)
        #expect(!PageBubbleOption.isOn(settings))
    }

    /// The option reaches the bar's state through the one factory: off, no bubble anywhere; on, today's bubble at the end of the page.
    @Test func theSwitchDecidesWhatTheBarHolds() {
        let settings = ExperimentalSettings(store: InMemorySettingsStore())
        func end() -> ReaderBottomBar.State {
            ReaderBottomBar.state(
                currentPage: 2, maxPage: 5, atPageEnd: true, voiceOver: false, pageBubble: PageBubbleOption.isOn(settings)
            )
        }
        #expect(end().centre.isEmpty)
        settings.set(.pageBubble, isOn: true)
        #expect(end().centre == [.pageBubble])
    }

    @Test func theSwitchIsLabelledAndExplainedWithItsOffPath() {
        #expect(ExperimentalFeature.pageBubble.title == "Pastille de page")
        #expect(ExperimentalFeature.pageBubble.explanation == PageBubbleOption.explanation)
        #expect(PageBubbleOption.explanation.contains("Désactivé"))
        #expect(PageBubbleOption.explanation.contains("« … »"), "the page choice stays reachable without the bubble")
    }
}
