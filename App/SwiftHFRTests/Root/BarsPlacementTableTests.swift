import Foundation
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing

/// #1549: every placement that depends on « where are the bars » in one table, per display and orientation: the reader's controls
/// (`ReaderBottomBar.placement`), a list's pager (`PagerPlacement`), the thumb actions and the account button, and what a docked
/// composer does to the reader's bars. It replaces nothing (`ReaderBottomBarTests`, `PagerPlacementTests`, `ComposerPlacementTests`
/// stay): it is the one place where the placements are read side by side, so two of them disagreeing is a line to read, not a
/// finding for the next device check. The rows marked `DISAGREE` stay as they are, by the operator's decision (2026-12-08, #1549).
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

    /// The composer's placement per idiom the root decided and switch (#1549: the root's idiom, not the device's): the last column of
    /// the table, the same on every row of it, whatever the display kind.
    @Test(arguments: [
        (UIUserInterfaceIdiom.phone, true, ComposerPlacement.docked), (.phone, false, .cover),
        (.pad, true, .sheet), (.pad, false, .sheet)
    ])
    func theComposerPlacementFollowsTheRootsIdiomAndTheSwitch(idiom: UIUserInterfaceIdiom, modern: Bool, expected: ComposerPlacement) {
        let settings = ExperimentalSettings(store: InMemorySettingsStore())
        settings.set(.modernComposer, isOn: modern)
        #expect(ComposerPlacement.reader(experimental: settings, rootIdiom: idiom) == expected)
    }

    /// The whole grid of the bars' rule against literal answers written before #1549 (the rule itself is untouched by it): a
    /// guard that the signals' refactor, pinned by `PhoneDisplayPolicyTests`, moved no placement. Each answer fails if the rule changes.
    @Test func everyInputOfTheRuleAnswersAsBefore() {
        struct Case {
            var window: WindowShape
            var cover: Bool
            var inner: Bool
            var other: Bool
        }
        let windows = [
            Case(window: WindowShape(isPortrait: true, horizontalSafeAreaInset: 0), cover: true, inner: false, other: false),
            Case(window: WindowShape(isPortrait: false, horizontalSafeAreaInset: 0), cover: true, inner: true, other: false),
            Case(window: WindowShape(isPortrait: true, horizontalSafeAreaInset: 44), cover: true, inner: false, other: false),
            Case(window: WindowShape(isPortrait: false, horizontalSafeAreaInset: 59), cover: true, inner: true, other: false),
            Case(
                window: WindowShape(isPortrait: true, horizontalSafeAreaInset: 44, hasOneSidedInset: true),
                cover: true, inner: true, other: true
            ),
            Case(
                window: WindowShape(isPortrait: false, horizontalSafeAreaInset: 44, hasOneSidedInset: true),
                cover: true, inner: true, other: true
            )
        ]
        for (window, cover, inner, other) in windows.map({ ($0.window, $0.cover, $0.inner, $0.other) }) {
            #expect(PhoneDisplayPolicy.barsInSideColumn(isPhone: true, kind: .duoCover, window: window) == cover, "\(window)")
            #expect(PhoneDisplayPolicy.barsInSideColumn(isPhone: true, kind: .duoInner, window: window) == inner, "\(window)")
            #expect(PhoneDisplayPolicy.barsInSideColumn(isPhone: true, kind: .other, window: window) == other, "\(window)")
            for kind in [PhoneDisplayKind.duoCover, .duoInner, .other] {
                #expect(!PhoneDisplayPolicy.barsInSideColumn(isPhone: false, kind: kind, window: window), "\(window) on a non-phone")
            }
        }
    }

    /// Outside the roots (a reader hosted alone, a preview) the device's idiom stands in.
    @Test func withoutARootTheDevicesIdiomStandsIn() {
        #expect(ComposerPlacement.isPhone(rootIdiom: nil) == (UIDevice.current.userInterfaceIdiom == .phone))
    }

    /// #1549: `RootLayout` publishes the idiom it decided, so a descendant reads it and not the device.
    @Test func theRootPublishesItsIdiomToItsDescendants() throws {
        let source = try String(
            contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                .appending(path: "SwiftHFR/Root/RootNavigationView.swift"),
            encoding: .utf8
        )
        #expect(source.contains(".environment(\\.rootLayoutIdiom, idiom)"))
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
