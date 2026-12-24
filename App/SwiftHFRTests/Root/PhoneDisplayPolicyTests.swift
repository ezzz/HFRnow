@testable import SwiftHFR
import Testing

/// LOT-147 (GAP-713): which iPhone Duo display the scene is on, and the cover screen's thumb-reach rule, as legacy's
/// `PhoneDisplayPolicy` @ 87fe0d1c (`HFRswiftTests/PhoneDisplayPolicyTests.swift:1-79`).
struct PhoneDisplayPolicyTests {
    private let portrait = WindowShape(isPortrait: true, horizontalSafeAreaInset: 0)
    /// The cover screen: its system chrome is a vertical strip on the right edge (Mac check of `87fe0d1c` on #372, check 2a).
    private let portraitWithSideStrip = WindowShape(isPortrait: true, horizontalSafeAreaInset: 44)
    /// A regular iPhone in landscape has side insets for the sensor housing.
    private let landscapeWithSideInsets = WindowShape(isPortrait: false, horizontalSafeAreaInset: 59)

    @Test func theCoverScreenIsRecognisedByItsSideStripInPortrait() {
        #expect(kind(window: portraitWithSideStrip) == .duoCover)
    }

    @Test func theCoverScreenIsRecognisedByTheModelWithoutAStripAndInLandscape() {
        #expect(kind(foldable: true, window: portrait) == .duoCover)
        #expect(kind(foldable: true, window: landscapeWithSideInsets) == .duoCover)
    }

    @Test func theCoverScreenIsRecognisedOnceUnfoldedThisLaunch() {
        #expect(kind(window: portrait, seenUnfolded: true) == .duoCover)
    }

    @Test func aRegularIPhoneIsNotACoverScreen() {
        #expect(kind(window: portrait) == .other)
        #expect(kind(window: landscapeWithSideInsets) == .other)
        // A side inset counts in portrait only: no other iPhone has one there.
        #expect(kind(window: WindowShape(isPortrait: false, horizontalSafeAreaInset: 44)) == .other)
    }

    @Test func theSplitRootOnAPhoneIsTheInnerDisplay() {
        #expect(kind(sidebar: true, foldable: true, window: portrait) == .duoInner)
        #expect(kind(sidebar: true, window: portraitWithSideStrip) == .duoInner)
    }

    @Test func anIPadIsNeverADuoDisplay() {
        #expect(kind(isPhone: false, sidebar: true, foldable: true, window: portraitWithSideStrip, seenUnfolded: true) == .other)
        #expect(kind(isPhone: false, window: portraitWithSideStrip) == .other)
    }

    @Test func theFoldableModelIdentifiers() {
        #expect(PhoneDisplayPolicy.isFoldableModel("iPhone19,4"))
        #expect(!PhoneDisplayPolicy.isFoldableModel("iPhone18,1"))
        #expect(!PhoneDisplayPolicy.isFoldableModel(""))
        #expect(!PhoneDisplayPolicy.currentModelIdentifier.isEmpty)
    }

    /// The toolbar column's thumb-reach layout applies on the cover screen only (`PhoneDisplayPolicy.placesThumbActionsAtBottom`).
    @Test func thumbActionsGoToTheBottomOnTheCoverScreenOnly() {
        #expect(PhoneDisplayPolicy.placesThumbActionsAtBottom(kind: .duoCover))
        #expect(!PhoneDisplayPolicy.placesThumbActionsAtBottom(kind: .duoInner))
        #expect(!PhoneDisplayPolicy.placesThumbActionsAtBottom(kind: .other))
        #expect(PhoneDisplayKind.duoCover.placesThumbActionsAtBottom)
        #expect(!PhoneDisplayKind.other.placesThumbActionsAtBottom)
    }

    /// « Retour » at the bottom: a pushed screen on the cover screen, nothing else (`CoverScreenThumbActions.swift:26` @ 87fe0d1c).
    @Test func onlyAPushedScreenOfTheCoverScreenGetsRetour() {
        #expect(PhoneDisplayPolicy.showsBottomBackButton(kind: .duoCover, isPushed: true))
        #expect(!PhoneDisplayPolicy.showsBottomBackButton(kind: .duoCover, isPushed: false))
        for kind in [PhoneDisplayKind.duoInner, .other] {
            #expect(!PhoneDisplayPolicy.showsBottomBackButton(kind: kind, isPushed: true))
            #expect(!PhoneDisplayPolicy.showsBottomBackButton(kind: kind, isPushed: false))
        }
    }

    /// #1419: the bars are in a side column on the cover screen, on the inner screen in landscape (the operator's device check of
    /// 2026-11-29), and in any phone window inset on one side only; never on a regular iPhone (both sides inset in landscape),
    /// never on an iPad, never on the inner screen in portrait without a one-sided inset.
    @Test func theBarsAreInASideColumnOnTheDuosScreensOnly() {
        func column(_ kind: PhoneDisplayKind, _ window: WindowShape, phone isPhone: Bool = true) -> Bool {
            PhoneDisplayPolicy.barsInSideColumn(isPhone: isPhone, kind: kind, window: window)
        }
        let innerLandscape = WindowShape(isPortrait: false, horizontalSafeAreaInset: 0)
        let oneSided = WindowShape(isPortrait: true, horizontalSafeAreaInset: 84, hasOneSidedInset: true)
        #expect(column(.duoCover, portrait))
        #expect(column(.duoInner, innerLandscape))
        #expect(column(.other, oneSided))
        #expect(!column(.duoInner, portrait))
        #expect(!column(.other, landscapeWithSideInsets))
        #expect(!column(.other, portrait))
        #expect(!column(.duoInner, innerLandscape, phone: false))
        #expect(!column(.other, oneSided, phone: false))
    }

    /// #1549: the two geometric facts about the system's side chrome differ, and each is pinned where it does. `hasSideChromeInPortrait`
    /// (the display kind's) needs portrait and any side inset; `hasOneSidedInset` (the bars' rule) needs one side only, in any
    /// orientation.
    @Test func theTwoSideChromeSignalsAreKeptAndEachIsPinned() {
        let stripInPortrait = WindowShape(isPortrait: true, horizontalSafeAreaInset: 44, hasOneSidedInset: true)
        let stripInLandscape = WindowShape(isPortrait: false, horizontalSafeAreaInset: 44, hasOneSidedInset: true)
        let bothSidesInPortrait = WindowShape(isPortrait: true, horizontalSafeAreaInset: 44, hasOneSidedInset: false)
        let housingInLandscape = WindowShape(isPortrait: false, horizontalSafeAreaInset: 59, hasOneSidedInset: false)
        let noInset = WindowShape(isPortrait: true, horizontalSafeAreaInset: 0)
        // Agree: a strip in portrait, nothing, the sensor housing in landscape.
        #expect(stripInPortrait.hasSideChromeInPortrait && stripInPortrait.hasOneSidedInset)
        #expect(!noInset.hasSideChromeInPortrait && !noInset.hasOneSidedInset)
        #expect(!housingInLandscape.hasSideChromeInPortrait && !housingInLandscape.hasOneSidedInset)
        // Differ: the strip in landscape is a column but not « in portrait »; both sides inset in portrait is the reverse.
        #expect(!stripInLandscape.hasSideChromeInPortrait && stripInLandscape.hasOneSidedInset)
        #expect(bothSidesInPortrait.hasSideChromeInPortrait && !bothSidesInPortrait.hasOneSidedInset)
        // Each feeds its own rule, and only that one: the kind reads the first, the bars the second.
        #expect(kind(window: stripInLandscape) == .other)
        #expect(kind(window: bothSidesInPortrait) == .duoCover)
        #expect(PhoneDisplayPolicy.barsInSideColumn(isPhone: true, kind: .other, window: stripInLandscape))
        #expect(!PhoneDisplayPolicy.barsInSideColumn(isPhone: true, kind: .other, window: bothSidesInPortrait))
    }

    private func kind(
        isPhone: Bool = true, sidebar: Bool = false, foldable: Bool = false, window: WindowShape, seenUnfolded: Bool = false
    ) -> PhoneDisplayKind {
        PhoneDisplayPolicy.displayKind(
            isPhone: isPhone, usesSidebarRoot: sidebar, isFoldableModel: foldable, window: window,
            hasShownExpandedLayoutThisLaunch: seenUnfolded
        )
    }
}
