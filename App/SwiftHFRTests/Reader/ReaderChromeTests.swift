import CoreGraphics
import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit

/// LOT-186: the reader's bottom bar (legacy ‹ › and page menu, #428) and the scroll math with the page under the bars.
@MainActor
struct ReaderChromeTests {
    @Test func aPositionIsTheContentAtTheBarsEdge() {
        #expect(ReaderScrollGeometry.readingTop(offsetY: 400, obscuredTop: 100) == 500)
        #expect(ReaderScrollGeometry.offsetY(readingTop: 500, obscuredTop: 160) == 340)
        // The top of the page sits right under the bar, never below it with a gap.
        #expect(ReaderScrollGeometry.offsetY(readingTop: 0, obscuredTop: 100) == -100)
        #expect(ReaderScrollGeometry.offsetY(readingTop: 30, obscuredTop: 100) == -70)
        #expect(ReaderScrollGeometry.offsetY(readingTop: -40, obscuredTop: 100) == -100)
    }

    @Test func aBannerShownOrHiddenKeepsTheMessageAtTheBarsEdge() {
        // Reading at content 500 under a 100-point bar; a 60-point banner appears, then goes away.
        #expect(ReaderScrollGeometry.offsetY(keeping: 400, from: 100, to: 160) == 340)
        #expect(ReaderScrollGeometry.offsetY(keeping: 340, from: 160, to: 100) == 400)
        // At the top of the page: still at the top, under the new bars.
        #expect(ReaderScrollGeometry.offsetY(keeping: -100, from: 100, to: 160) == -160)
        #expect(ReaderScrollGeometry.offsetY(keeping: -160, from: 160, to: 100) == -100)
        // The first layout: from no inset to the bars.
        #expect(ReaderScrollGeometry.offsetY(keeping: 0, from: 0, to: 100) == -100)
    }

    /// #1419, #1418: where iOS lays the bars in its side column (the Duo's cover screen, its inner screen in landscape) the
    /// controls are a rail. The rail's items are the same mid page and at the end of the page (‹ › in one pill, reply; no second
    /// « Actualiser », the top one is in the same column), and the "N / M" bubble is the only control the end adds, outside the
    /// rail. A visible tab bar still takes the strip (#649).
    @Test func inASideColumnTheRailKeepsItsItemsAndTheEndAddsOnlyTheBubble() {
        #expect(ReaderBottomBar.placement(rootHasTabBar: true, tabBar: .hidden, sideColumn: true) == .rail)
        #expect(ReaderBottomBar.placement(rootHasTabBar: false, tabBar: .automatic, sideColumn: true) == .rail)
        #expect(ReaderBottomBar.placement(rootHasTabBar: true, tabBar: .automatic, sideColumn: true) == .inset)
        #expect(ReaderBottomBar.placement(rootHasTabBar: true, tabBar: .hidden, sideColumn: false) == .bottomBar)
        #expect(ReaderBottomBar.placement(rootHasTabBar: false, tabBar: .automatic, sideColumn: false) == .bottomBar)
        func state(_ atEnd: Bool, _ placement: ReaderBottomBar.Placement) -> ReaderBottomBar.State {
            ReaderBottomBar.state(
                currentPage: 2, maxPage: 3, atPageEnd: atEnd, voiceOver: false, placement: placement, pageBubble: true
            )
        }
        let (mid, end) = (state(false, .rail), state(true, .rail))
        #expect(mid.leading == end.leading && mid.trailing == end.trailing && mid.separatesArrows == end.separatesArrows)
        #expect(end.trailing == [.reply] && !end.separatesArrows)
        #expect(mid.centre.isEmpty && end.centre == [.pageBubble])
        // Elsewhere the end of the page keeps its own refresh and two arrow pills (#820, #965).
        #expect(state(true, .bottomBar).trailing == [.refresh, .reply] && state(true, .bottomBar).separatesArrows)
    }

    /// #1419, the operator's call on the inner screen's follow-up: one place says which container holds what at the end of the
    /// page, for every placement. The system bar keeps one height by itself; the strip under the page either holds controls
    /// that are there all along (beside a tab bar, ‹ › at least) or keeps one height (beside a side column), so the end of the
    /// page never changes the page's bottom inset. The renderers (`ReaderPageControls`, `ReaderPageStrip`) only draw these.
    @Test func oneStateSaysWhatEachContainerHoldsInEveryPlacement() {
        typealias Pills = ReaderBottomBar.Pills
        func state(_ atEnd: Bool, _ placement: ReaderBottomBar.Placement) -> ReaderBottomBar.State {
            ReaderBottomBar.state(
                currentPage: 2, maxPage: 3, atPageEnd: atEnd, voiceOver: false, placement: placement, pageBubble: true
            )
        }
        // A plain bottom bar: everything in the bar, no strip.
        #expect(state(true, .bottomBar).bar == Pills(leading: [.previous, .next], centre: [.pageBubble], trailing: [.refresh, .reply]))
        #expect(state(true, .bottomBar).strip.isEmpty && state(false, .bottomBar).strip.isEmpty)
        // A side column: the same bar mid page and at the end; the bubble alone in a strip of one height.
        #expect(state(true, .rail).bar == state(false, .rail).bar)
        #expect(state(true, .rail).bar == Pills(leading: [.previous, .next], centre: [], trailing: [.reply]))
        #expect(state(true, .rail).strip == Pills(centre: [.pageBubble]) && state(false, .rail).strip.isEmpty)
        #expect(state(true, .rail).stripKeepsHeight && state(false, .rail).stripKeepsHeight)
        // Beside a visible tab bar: no bar, the strip holds everything, ‹ › mid page as at the end.
        #expect(state(true, .inset).bar.isEmpty && state(false, .inset).bar.isEmpty)
        #expect(state(false, .inset).strip.leading == [.previous, .next] && state(true, .inset).strip.leading == [.previous, .next])
        #expect(!state(true, .inset).stripKeepsHeight && !state(true, .bottomBar).stripKeepsHeight)
    }

    /// #1622: the strip under the page drew nothing, so the reader's black showed through under the « N / M » bubble. It now has
    /// the reader's page colour for the theme (what the web view's layer shows), in light and in dark.
    @Test func theStripUnderThePageHasTheReadersBackgroundForTheTheme() throws {
        func rgb(_ color: Color, dark: Bool) -> [Int] {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light))
                .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            return [red, green, blue].map { Int(($0 * 255).rounded()) }
        }
        let catalog = try ThemeFixtures.catalog()
        let model = ThemeSettingsModel(store: InMemorySettingsStore(), catalog: catalog)
        model.select(try #require(catalog.themes.first { $0.id == "test-theme" }))
        var doux = ThemeAppearance.standard
        doux.lightStyle = .doux
        let noelModel = ThemeSettingsModel(store: InMemorySettingsStore(), catalog: ThemeCatalog.bundled)
        noelModel.select(try #require(ThemeCatalog.bundled.themes.first { $0.id == "noel-abuse" }))
        #expect(rgb(ReaderPageStrip.backdrop(for: .standard), dark: false) == [0xFF, 0xFF, 0xFF]) // Legacy, light
        // Not a constant: a gallery theme's page is its own surface, Doux's is warm in light.
        #expect(rgb(ReaderPageStrip.backdrop(for: model.appearance), dark: true) == [0x1A, 0x24, 0x30])
        #expect(rgb(ReaderPageStrip.backdrop(for: doux), dark: false) == [0xF5, 0xF4, 0xEF])
        // #1617: Noël abusé's drawn backdrop runs behind the reader, so its strip paints nothing over it.
        var alpha: CGFloat = 1
        UIColor(ReaderPageStrip.backdrop(for: noelModel.appearance)).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark))
            .getRed(nil, green: nil, blue: nil, alpha: &alpha)
        #expect(alpha == 0)
    }

    /// #1622: the strip's views have no unit seam; this guards that the bubble's strip draws the backdrop (the pills above a tab bar
    /// do not, the page shows through them) and that the web view's fill follows the theme. Deleting either brings the black back.
    @Test func theStripAndTheWebViewDrawTheThemesBackground() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Reader/ReaderPageControls.swift")
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("state.strip.centre.isEmpty ? Color.clear : Self.backdrop"), "and only while it holds the bubble")
        // The web view's own fill follows the theme too, not `.systemBackground` (black in dark).
        let controller = try String(
            contentsOf: url.deletingLastPathComponent().appending(path: "ReaderWebController+Scripts.swift"), encoding: .utf8
        )
        #expect(controller.contains("webView.backgroundColor = background"))
    }

    @Test func thePageMenuOffersTheLastThreePagesAfterPageOne() {
        #expect(ReaderPageMenu.finalTargets(maxPage: 1).isEmpty)
        #expect(ReaderPageMenu.finalTargets(maxPage: 2) == [2])
        #expect(ReaderPageMenu.finalTargets(maxPage: 3) == [2, 3])
        #expect(ReaderPageMenu.finalTargets(maxPage: 4) == [2, 3, 4])
        #expect(ReaderPageMenu.finalTargets(maxPage: 5) == [3, 4, 5])
        #expect(ReaderPageMenu.finalTargets(maxPage: 1200) == [1198, 1199, 1200])
    }

    /// Legacy `pageChoiceMenuFinalTargets` (`MessagesView.swift:5019-5026` @ 87fe0d1c), restated literally as the oracle.
    private func legacyFinalTargets(_ maxPage: Int) -> [Int] {
        guard maxPage > 1 else { return [] }
        var seen: Set<Int> = [1]
        return [maxPage - 2, maxPage - 1, maxPage].compactMap { target in
            guard (2...maxPage).contains(target), seen.insert(target).inserted else { return nil }
            return target
        }
    }

    /// Issue #821: legacy's `pageChoiceMenuItems` (`MessagesView.swift:5029-5046` @ 87fe0d1c), numbers and not "Première page"
    /// / "Dernière page", whose "Dernière page" next to "Dernier post" read as the same thing.
    @Test func thePageMenuItemsAreLegacysNumberedPagesInLegacysOrder() {
        #expect(ReaderPageMenu.items(maxPage: 1).isEmpty)
        for maxPage in [2, 3, 40, 1126] {
            let expected: [ReaderPageMenu.Item] = [.page(1), .ask] + legacyFinalTargets(maxPage).map(ReaderPageMenu.Item.page) + [.lastPost]
            #expect(ReaderPageMenu.items(maxPage: maxPage) == expected)
        }
        #expect(ReaderPageMenu.items(maxPage: 2).map(\.title) == ["Page 1", "Page …", "Page 2", "Dernier post"])
        #expect(ReaderPageMenu.items(maxPage: 1126).map(\.title)
            == ["Page 1", "Page …", "Page 1124", "Page 1125", "Page 1126", "Dernier post"])
    }

    /// Issue #823: the "Page numéro" sheet's rules (`Common.swift:3063-3190` @ 87fe0d1c).
    @Test func theSheetStepsAndClampsAsLegacyDoes() {
        func step(_ input: String, _ kind: ReaderPagePicker.Step) -> String { ReaderPagePicker.stepped(input, by: kind, maxPage: 1126) }
        #expect(step("5", .minusTen) == "1")
        #expect(step("1", .minusOne) == "1")
        #expect(step("12", .minusTen) == "2")
        #expect(step("1125", .plusOne) == "1126")
        #expect(step("1126", .plusOne) == "1126")
        #expect(step("1120", .plusTen) == "1126")
        #expect(step("600", .plusTen) == "610")
        // Text that is no page reads as page 1; a page past the end is held at the last one before stepping.
        #expect(step("", .plusOne) == "2")
        #expect(step("abc", .minusOne) == "1")
        #expect(step("5000", .minusOne) == "1125")
        #expect(ReaderPagePicker.Step.allCases.map(\.title) == ["-10", "-1", "+1", "+10"])
    }

    @Test func theSheetOpensOnlyAPageOfTheTopic() {
        #expect(ReaderPagePicker.target("1126", maxPage: 1126) == 1126)
        #expect(ReaderPagePicker.target(" 7 ", maxPage: 1126) == 7)
        #expect(ReaderPagePicker.target("0", maxPage: 1126) == nil)
        #expect(ReaderPagePicker.target("1127", maxPage: 1126) == nil)
        #expect(ReaderPagePicker.target("", maxPage: 1126) == nil)
        #expect(ReaderPagePicker.resolved("99999", maxPage: 1126) == 1126)
        #expect(ReaderPagePicker.clamped(-3, maxPage: 40) == 1)
    }

    @Test func theMenuActionsOpenTheRightPageAndAnchor() {
        func go(_ item: ReaderPageMenu.Item) -> [Int]? {
            ReaderPageMenu.destination(of: item, maxPage: 40).map { [$0.page, $0.atLastMessage ? 1 : 0] }
        }
        #expect(go(.page(1)) == [1, 0])
        #expect(go(.ask) == nil)
        #expect(go(.page(39)) == [39, 0])
        #expect(go(.page(40)) == [40, 0])
        #expect(go(.lastPost) == [40, 1])
    }

    /// Legacy ‹ opens the previous page at its last message, › the next one at its top, "Dernier post" the last page at its
    /// last message (`MessagesView.swift:4168-4178, 4234-4236` @ 2440d79).
    @Test func previousPageAndLastPostOpenAtTheLastMessageNextPageAtTheTop() async {
        let pages = FakeTopicPages()
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(readerTopic), page: 3), title: "Sujet", source: pages)
        await reader.onAppear()
        await reader.goToPage(2, atLastMessage: true)
        #expect(reader.page?.currentPage == 2)
        #expect(reader.document?.anchor == 201)
        await reader.goToPage(3)
        #expect(reader.document?.anchor == nil)
        await reader.goToPage(5, atLastMessage: true)
        #expect(reader.document?.anchor == 501)
        #expect(pages.requests.map(\.page) == [3, 2, 3, 5])
        // "Réessayer" after a failed ‹ asks again for the last message.
        pages.handler = { (_) async throws(ListLoadError) -> ReaderPage in throw .offline }
        await reader.goToPage(4, atLastMessage: true)
        #expect(reader.error == .offline)
        pages.handler = { target in readerPage(page: target.page) }
        await reader.retry()
        #expect(reader.page?.currentPage == 4)
        #expect(reader.document?.anchor == 401)
    }
}
