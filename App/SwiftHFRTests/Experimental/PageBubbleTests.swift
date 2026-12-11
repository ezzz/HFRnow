import HFRStorage
@testable import SwiftHFR
import Testing

/// The « N / M » page bubble of Réglages › Expérimental › « Pastille de page » (#1690): off by default, listed under « Lecteur »,
/// its switch read through `ExperimentalSettings`. What the bar does with it is in `ReaderBottomBarTests`.
@MainActor
struct PageBubbleTests {
    @Test func theOptionIsOffByDefaultAndListedUnderTheReader() {
        let settings = ExperimentalSettings(store: InMemorySettingsStore())
        #expect(ExperimentalFeature.pageBubble.theme == .reader)
        #expect(ExperimentalFeature.pageBubble.issue == 1690)
        #expect(!PageBubbleOption.isOn(settings, on: .other))
        #expect(!PageBubbleOption.isOn(nil, on: .other), "previews and hosted tests without the environment get the default: no bubble")
    }

    @Test func switchingItOnBringsTheBubbleBackAndKeepsItsKey() {
        let store = InMemorySettingsStore()
        let settings = ExperimentalSettings(store: store)
        settings.set(.pageBubble, isOn: true)
        #expect(PageBubbleOption.isOn(settings, on: .other))
        #expect(store.rawValue(forKey: "experimental.pageBubble") == .bool(true))
        #expect(PageBubbleOption.isOn(ExperimentalSettings(store: store), on: .other))
        settings.set(.pageBubble, isOn: false)
        #expect(!PageBubbleOption.isOn(settings, on: .other))
    }

    /// The option reaches the bar's state through the one factory: off, no bubble anywhere; on, today's bubble at the end of the page.
    @Test func theSwitchDecidesWhatTheBarHolds() {
        let settings = ExperimentalSettings(store: InMemorySettingsStore())
        func end() -> ReaderBottomBar.State {
            ReaderBottomBar.state(
                currentPage: 2, maxPage: 5, atPageEnd: true, voiceOver: false, pageBubble: PageBubbleOption.isOn(settings, on: .other)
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

    /// #1690: by default the bar has no « N / M » bubble, at the end of the page and for VoiceOver alike; the rest of the bar is
    /// what it was (‹ › in two pills and refresh + reply at the end, ‹ › in one pill mid page).
    @Test(arguments: [false, true], [false, true])
    func byDefaultTheBarHasNoPageBubble(atPageEnd: Bool, voiceOver: Bool) {
        let state = ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: atPageEnd, voiceOver: voiceOver)
        #expect(!state.showsPageBubble && state.centre.isEmpty && !state.offersPageBubble)
        for placement in [ReaderBottomBar.Placement.bottomBar, .inset, .rail] {
            let placed = ReaderBottomBar.state(
                currentPage: 3, maxPage: 5, atPageEnd: atPageEnd, voiceOver: voiceOver, placement: placement
            )
            #expect(!placed.bar.centre.contains(.pageBubble) && !placed.strip.centre.contains(.pageBubble), "\(placement)")
        }
        let end = ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: true, voiceOver: false)
        #expect(end.bar == ReaderBottomBar.Pills(leading: [.previous, .next], centre: [], trailing: [.refresh, .reply]))
        #expect(end.separatesArrows)
    }

    /// #1690: the option off leaves the iPhone Duo's rail without a strip (no empty 44 pt band); on, the strip keeps its height.
    @Test func theRailKeepsItsStripOnlyWithTheOption() {
        let off = ReaderBottomBar.state(currentPage: 2, maxPage: 3, atPageEnd: true, voiceOver: false, placement: .rail)
        #expect(off.strip.isEmpty && !off.stripKeepsHeight)
        let withOption = ReaderBottomBar.state(
            currentPage: 2, maxPage: 3, atPageEnd: true, voiceOver: false, placement: .rail, pageBubble: true
        )
        #expect(withOption.strip == ReaderBottomBar.Pills(centre: [.pageBubble]) && withOption.stripKeepsHeight)
    }

    /// #1690: the rule that decides whether the bubble is drawn, for every input.
    @Test(arguments: [false, true], [false, true])
    func theBubbleRuleNeedsTheOptionThenTheEndOrVoiceOver(atPageEnd: Bool, voiceOver: Bool) {
        #expect(!PageBubbleOption.shows(isOn: false, atPageEnd: atPageEnd, voiceOver: voiceOver))
        #expect(PageBubbleOption.shows(isOn: true, atPageEnd: atPageEnd, voiceOver: voiceOver) == (atPageEnd || voiceOver))
    }
}
