import Foundation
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
            ReaderBottomBar.state(currentPage: page, maxPage: max, atPageEnd: atEnd, placement: placement).prominent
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
        let middle = ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: true)
        #expect(middle.bar.leading.contains(.next) && middle.separatesArrows)
        let rail = ReaderBottomBar.state(currentPage: 3, maxPage: 5, atPageEnd: true, placement: .rail)
        #expect(rail.bar.leading.contains(.next) && !rail.separatesArrows)
        let last = ReaderBottomBar.state(currentPage: 5, maxPage: 5, atPageEnd: true)
        #expect(last.bar.trailing.contains(.refresh) && last.prominent == .refresh)
    }

    /// The filled action is the system's prominent glass, as legacy (`MessagesView.swift:7371-7403` @ 87fe0d1c, #545): no fill or label
    /// colour of the app's own.
    @Test func theFilledActionIsLegacysProminentGlass() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Reader/ReaderProminentStyle.swift")
        let source = try String(contentsOf: file, encoding: .utf8)
        #expect(source.contains("if isProminent { buttonStyle(.glassProminent) } else { self }"))
    }
}
