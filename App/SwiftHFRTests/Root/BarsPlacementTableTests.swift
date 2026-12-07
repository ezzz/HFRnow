import Foundation
@testable import SwiftHFR
import SwiftUI
import Testing

/// #1549: every placement that depends on « where are the bars » in one table, per display and orientation: the reader's controls
/// (`ReaderBottomBar.placement`), a list's pager (`PagerPlacement`), the thumb actions and the account button, and what a docked
/// composer does to the reader's bars. It replaces nothing (`ReaderBottomBarTests`, `PagerPlacementTests`, `ComposerPlacementTests`
/// stay): it is the one place where the placements are read side by side, so two of them disagreeing is a line to read, not a
/// finding for the next device check. The rows marked `DISAGREE` are the ones #1549 leaves to the Duo simulator.
@MainActor
struct BarsPlacementTableTests {
    /// What each placement answers on one display.
    struct Row: Equatable {
        var reader: ReaderBottomBar.Placement
        var pager: PagerPlacement
        var thumbActionsAtBottom: Bool
        var sideColumn: Bool
    }

    /// The reader's tab bar rule is the real one: compact width, its own tab selected.
    private func row(
        kind: PhoneDisplayKind, isPortrait: Bool, hasOneSidedInset: Bool = false, rootHasTabBar: Bool, compact: Bool
    ) -> Row {
        let window = WindowShape(
            isPortrait: isPortrait, horizontalSafeAreaInset: hasOneSidedInset ? 44 : 0, hasOneSidedInset: hasOneSidedInset
        )
        let sideColumn = PhoneDisplayPolicy.barsInSideColumn(isPhone: true, kind: kind, window: window)
        let tabBar = ReaderTabBar.visibility(sizeClass: compact ? .compact : .regular, isSelectedTab: true)
        return Row(
            reader: ReaderBottomBar.placement(rootHasTabBar: rootHasTabBar, tabBar: tabBar, sideColumn: sideColumn),
            pager: PagerPlacement(rootHasTabBar: rootHasTabBar),
            thumbActionsAtBottom: kind.placesThumbActionsAtBottom,
            sideColumn: sideColumn
        )
    }

    @Test func theCoverScreenHasOneColumnAndEveryPlacementFollowsIt() {
        for isPortrait in [true, false] {
            #expect(
                row(kind: .duoCover, isPortrait: isPortrait, rootHasTabBar: true, compact: true)
                    == Row(reader: .rail, pager: .inset, thumbActionsAtBottom: true, sideColumn: true)
            )
        }
    }

    @Test func theInnerScreenInPortraitHasNoColumn() {
        #expect(
            row(kind: .duoInner, isPortrait: true, rootHasTabBar: false, compact: false)
                == Row(reader: .bottomBar, pager: .bottomBar, thumbActionsAtBottom: false, sideColumn: false)
        )
    }

    /// DISAGREE (#1549): the reader and the iOS bars are in the column, the list's pager and the thumb actions are not.
    @Test func theInnerScreenInLandscapeHasAColumnOnlyTheReaderFollows() {
        #expect(
            row(kind: .duoInner, isPortrait: false, rootHasTabBar: false, compact: false)
                == Row(reader: .rail, pager: .bottomBar, thumbActionsAtBottom: false, sideColumn: true)
        )
    }

    /// DISAGREE (#1549): a window of another kind with only a one-sided inset (the system's column) is a rail for the reader and
    /// nothing else.
    @Test func aWindowWithOnlyASideInsetIsARailForTheReaderAlone() {
        #expect(
            row(kind: .other, isPortrait: false, hasOneSidedInset: true, rootHasTabBar: true, compact: true)
                == Row(reader: .rail, pager: .inset, thumbActionsAtBottom: false, sideColumn: true)
        )
    }

    @Test func aRegularIPhoneHasNoColumnAnywhere() {
        for isPortrait in [true, false] {
            #expect(
                row(kind: .other, isPortrait: isPortrait, rootHasTabBar: true, compact: true)
                    == Row(reader: .bottomBar, pager: .inset, thumbActionsAtBottom: false, sideColumn: false)
            )
        }
    }

    /// A docked composer takes the reader's bar and its strip away on every iPhone display, whatever the column does (#1569).
    @Test func aDockedComposerMakesWayForTheReaderBarsEverywhere() {
        let placement = ComposerPlacement.reader(isPhone: true, modernComposer: true)
        #expect(placement == .docked)
        #expect(ReaderComposerGuard.hidesBottomBar(placement: placement, composerIsOpen: true))
        #expect(!ReaderComposerGuard.hidesBottomBar(placement: placement, composerIsOpen: false))
    }

    /// The placements read the one rule: no screen asks the display kind itself (`git grep duoCover` finds the policy only).
    @Test func onlyThePolicyNamesTheDisplayKinds() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "SwiftHFR")
        let enumerator = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            guard url.lastPathComponent != "PhoneDisplayPolicy.swift" else { continue }
            #expect(!text.contains(".duoCover") && !text.contains(".duoInner"), "\(url.lastPathComponent) reads the display kind")
        }
    }
}
