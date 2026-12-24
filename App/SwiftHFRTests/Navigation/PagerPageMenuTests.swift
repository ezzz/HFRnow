@testable import SwiftHFR
import Testing

/// The « n / m » of a list's pager (legacy `MainWindow.swift:1044-1049` @ 87fe0d1c, #1953) and the bounds that offer its picker.
struct PagerPageMenuTests {
    @Test func theLabelIsLegacysPageOverCount() {
        #expect(PagerPageMenu(current: 1, total: 10).label == "1 / 10")
        #expect(PagerPageMenu(current: 1, total: 10, isExact: false).label == "1 / 10+")
    }

    @Test func aSinglePageOffersNoPicker() {
        #expect(!PagerPageMenu(current: 1, total: 1).offersPicker)
        #expect(PagerPageMenu(current: 1, total: 2).offersPicker)
        #expect(PagerPageMenu(current: 1, total: 1, isExact: false).offersPicker)
    }

    @Test func aTotalBelowTheCurrentPageIsRaisedToIt() {
        #expect(PagerPageMenu(current: 7, total: 3).total == 7)
        #expect(PagerPageMenu(current: 0, total: 0).current == 1)
    }
}
