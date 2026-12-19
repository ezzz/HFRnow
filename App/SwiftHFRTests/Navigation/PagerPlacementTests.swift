import SwiftUI
import Testing

@testable import SwiftHFR

/// #565: which root was built (tab bar or sidebar), never the size class: a Plus / Pro Max iPhone in landscape is regular width with
/// the tab bar. The reader's controls read it (`ReaderBottomBar.placement`); a list's pager is legacy's glass row under both
/// roots (#1953).
@MainActor
@Suite("Root tab bar")
struct PagerPlacementTests {
    @Test("an iPhone at regular width (landscape Pro Max) has the tab bar")
    func phoneAtRegularWidthUsesInset() {
        #expect(RootNavigationView.rootHasTabBar(idiom: .phone, horizontal: .regular, vertical: .compact))
    }

    @Test("the unfolded iPhone Duo (regular in both dimensions) has the sidebar root, no tab bar (LOT-147)")
    func unfoldedDuoHasNoTabBar() {
        #expect(!RootNavigationView.rootHasTabBar(idiom: .phone, horizontal: .regular, vertical: .regular))
    }

    @Test("an iPad at regular width has the sidebar root, no tab bar")
    func padAtRegularWidthHasNoTabBar() {
        #expect(!RootNavigationView.rootHasTabBar(idiom: .pad, horizontal: .regular, vertical: .regular))
    }

    @Test("a compact-width iPad (Slide Over) has the tab bar")
    func compactPadHasTabBar() {
        #expect(RootNavigationView.rootHasTabBar(idiom: .pad, horizontal: .compact, vertical: .regular))
    }

    @Test("an iPhone at compact width has the tab bar")
    func compactPhoneHasTabBar() {
        #expect(RootNavigationView.rootHasTabBar(idiom: .phone, horizontal: .compact, vertical: .regular))
    }

    @Test("an unknown size class has the tab bar")
    func unknownSizeClassHasTabBar() {
        #expect(RootNavigationView.rootHasTabBar(idiom: .pad, horizontal: nil, vertical: .regular))
    }

    @Test("a screen outside the roots assumes the tab bar")
    func defaultAssumesTabBar() {
        #expect(EnvironmentValues().rootHasTabBar)
    }
}
