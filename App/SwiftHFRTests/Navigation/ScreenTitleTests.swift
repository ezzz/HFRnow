import Foundation
import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing

/// The title rule of the main and pushed screens (#977, #978, #865, #1693): a plain standard title in the bar, nothing to tap.
struct ScreenTitleTests {
    @Test func aMainScreenShowsItsBarTitleOnlyOnceItsLargeTitleIsGone() {
        #expect(!ScreenTitleStyle.largeThenInline.showsBarTitle(headerVisible: true))
        #expect(ScreenTitleStyle.largeThenInline.showsBarTitle(headerVisible: false))
    }

    @Test func aPushedScreenHasItsBarTitleFromTheStart() {
        #expect(ScreenTitleStyle.inline.showsBarTitle(headerVisible: true))
        #expect(ScreenTitleStyle.inline.showsBarTitle(headerVisible: false))
    }

    /// Favoris is a main screen; the category lists a forum row pushes get the bar title from the start.
    @Test func onlyTheFavoritesListIsAMainScreenAmongTheTopicLists() {
        #expect(ScreenTitleStyle.topicList(isFavoritesRoot: true) == .largeThenInline)
        #expect(ScreenTitleStyle.topicList(isFavoritesRoot: false) == .inline)
    }

    /// #1012: the bar's centre slot must never be empty, or the system drops it and the title never appears on the device.
    @Test func theCentreSlotIsNeverEmptyWhateverTheModeAndTheLargeTitle() {
        for style in [ScreenTitleStyle.largeThenInline, .inline] {
            for headerVisible in [true, false] {
                let presentation = style.presentation(headerVisible: headerVisible)
                #expect(presentation == (style.showsBarTitle(headerVisible: headerVisible) ? .shown : .reserved))
            }
        }
        #expect(ScreenTitleStyle.largeThenInline.presentation(headerVisible: true) == .reserved)
        #expect(ScreenTitleStyle.largeThenInline.presentation(headerVisible: false) == .shown)
        #expect(ScreenTitleStyle.inline.presentation(headerVisible: true) == .shown)
    }

    /// #2051: a category list has legacy's small bold title (`MainWindow.swift:819-833` @ 87fe0d1c); a main screen keeps the system's.
    @Test func onlyAPushedListHasTheSmallTitle() {
        #expect(ScreenTitleStyle.inline.isSmall && !ScreenTitleStyle.largeThenInline.isSmall)
    }

    /// A main screen starts on its large title, so the bar title is only reserved until the first crossing.
    @MainActor @Test func aMainScreenStartsWithItsLargeTitleOnScreen() {
        let visibility = TitleVisibility()
        #expect(ScreenTitleStyle.largeThenInline.presentation(headerVisible: visibility.isHeaderVisible) == .reserved)
        visibility.isHeaderVisible = false
        #expect(ScreenTitleStyle.largeThenInline.presentation(headerVisible: visibility.isHeaderVisible) == .shown)
    }

    /// VoiceOver reads the title as a header, never as a button (#1693).
    @MainActor @Test func theBarTitleIsAHeaderAndNotAButton() {
        #expect(BarTitle.traits.contains(.isHeader))
        #expect(!BarTitle.traits.contains(.isButton))
    }

    /// Legacy's line (`navigationSubtitleText`): « Page 1 / 500 »; « y+ » while the count is a lower bound (#980).
    @Test func thePageLineReadsPageXOverY() {
        #expect(PageLine.text(page: 1, count: 500, isExact: true) == "Page 1 / 500")
        #expect(PageLine.text(page: 3, count: 4, isExact: false) == "Page 3 / 4+")
        #expect(PageLine.text(page: 0, count: 0, isExact: true) == "Page 1 / 1")
        #expect(PageLine.text(page: 5, count: 3, isExact: true) == "Page 5 / 5")
    }

    private func content(page: Int, last: Int, hasNext: Bool, isExact: Bool = true) -> TopicListContent {
        let navigation = PageNavigation(
            current: page, last: last, isExact: isExact, nextPath: hasNext ? "/next" : nil, previousPath: page > 1 ? "/prev" : nil
        )
        return TopicListContent(page: TopicListPage(topics: [topicSummary(page)], navigation: navigation), isLoggedIn: false)
    }

    /// A pushed category list carries the line under its name; Favoris (a main screen), a one-page list and a list not yet loaded do not.
    @MainActor @Test func onlyAPushedPagedListWithSeveralPagesCarriesThePageLine() {
        let source = TopicSource.forum(.forum(1), title: "Hardware")
        let paged = content(page: 1, last: 500, hasNext: true)
        #expect(TopicListView.pageLine(for: paged, source: source, style: .inline) == "Page 1 / 500")
        #expect(TopicListView.pageLine(for: paged, source: source, style: .largeThenInline) == nil)
        #expect(TopicListView.pageLine(for: nil, source: source, style: .inline) == nil)
        #expect(TopicListView.pageLine(for: content(page: 1, last: 1, hasNext: false), source: source, style: .inline) == nil)
        #expect(TopicListView.pageLine(for: content(page: 2, last: 2, hasNext: false), source: source, style: .inline) == "Page 2 / 2")
        // HFR's pager is a window: a next page exists past the last link it shows, so the count is a lower bound.
        let window = content(page: 3, last: 3, hasNext: true, isExact: false)
        #expect(TopicListView.pageLine(for: window, source: source, style: .inline) == "Page 3 / 4+")
        #expect(TopicListView.pageLine(for: paged, source: .favorites, style: .inline) == nil)
    }

    /// iOS 26 (#1740): the large title counts as gone once more than half of it is under the bar, whatever its height.
    @Test func theLargeTitleIsGoneOnceHalfOfItIsUnderTheBar() {
        let top = LargeTitleScrollTracking.titleTop
        for height in [CGFloat(40), 90] {
            #expect(LargeTitleScrollTracking.showsTitle(scrolled: -80, height: height), "pulled down")
            #expect(LargeTitleScrollTracking.showsTitle(scrolled: top + height / 2 - 1, height: height))
            #expect(!LargeTitleScrollTracking.showsTitle(scrolled: top + height / 2 + 1, height: height))
        }
        #expect(LargeTitleScrollTracking.showsTitle(scrolled: 500, height: nil), "not laid out yet: as at landing")
    }
}
