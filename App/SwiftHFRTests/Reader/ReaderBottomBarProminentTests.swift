@testable import SwiftHFR
import Testing

/// Issue #1830: the filled action of the reader's bottom bar at the end of a page.
struct ReaderBottomBarProminentTests {
    /// Issue #1830 (legacy `shouldPromoteBottomNextPageButton` / `shouldShowBottomRefreshButton`, `MessagesView.swift:4972-4978`
    /// @ 87fe0d1c): at the end of a page with a next one › is filled, at the end of the last page « Actualiser » is, nothing mid-page.
    @Test func theEndOfAPageFillsTheNextActionOnly() {
        func prominent(
            _ page: Int, of max: Int, atEnd: Bool, _ placement: ReaderBottomBar.Placement = .bottomBar
        ) -> ReaderBottomBar.Control? {
            ReaderBottomBar.state(currentPage: page, maxPage: max, atPageEnd: atEnd, voiceOver: false, placement: placement).prominent
        }
        #expect(prominent(3, of: 5, atEnd: true) == .next)
        #expect(prominent(1, of: 5, atEnd: true) == .next)
        #expect(prominent(5, of: 5, atEnd: true) == .refresh)
        #expect(prominent(1, of: 1, atEnd: true) == .refresh, "a one-page topic: the end is the last page's")
        for page in [1, 3, 5] { #expect(prominent(page, of: 5, atEnd: false) == nil, "mid-page \(page)") }
        // Beside a tab bar the strip holds the same controls.
        #expect(prominent(3, of: 5, atEnd: true, .inset) == .next && prominent(5, of: 5, atEnd: true, .inset) == .refresh)
        // Side rail: › is filled at the end of a middle page; the last page has no second refresh there (#1418), so nothing is.
        #expect(prominent(3, of: 5, atEnd: true, .rail) == .next)
        #expect(prominent(5, of: 5, atEnd: true, .rail) == nil)
    }

    /// The filled control is one the bar draws; the side rail keeps one layout mid-page and at the end (#1418), so there › stays in
    /// the shared ‹ › pill.
    @Test func theFilledControlIsDrawnAndTheRailKeepsItsLayout() {
        let middle = ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: true, voiceOver: false)
        #expect(middle.bar.leading.contains(.next) && middle.separatesArrows)
        let rail = ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: true, voiceOver: false, placement: .rail)
        #expect(rail.bar.leading.contains(.next) && !rail.separatesArrows)
        let last = ReaderBottomBar.state(currentPage: 5, maxPage: 5, atPageEnd: true, voiceOver: false)
        #expect(last.bar.trailing.contains(.refresh) && last.prominent == .refresh)
    }

    /// #1830: the label on the filled pill holds 4.5:1 on the Legacy accent, whatever the hue and the appearance (the system's white
    /// label did not: 1.4:1 on the default day tint).
    @Test(arguments: [0.0, 0.1, 0.25, 0.4, 0.5, 190.0 / 360, 0.6, 0.7, 0.85, 1.0])
    func theLabelOnTheLegacyAccentHoldsFourPointFive(hue: Double) {
        for fill in [ThemeAppearance.dayTint(hue: hue), ThemeAppearance.nightTint(hue: hue)] {
            #expect(ProminentLabel.color(on: fill).contrast(with: fill) >= 4.5, "hue \(hue)")
        }
    }
}
