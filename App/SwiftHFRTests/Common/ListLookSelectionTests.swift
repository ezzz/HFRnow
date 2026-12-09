@testable import SwiftHFR
import SwiftUI
import Testing

/// #1073 item 4: a selected row is a light accent tint in the classic look too, not the system's solid accent fill.
@MainActor
struct ListLookSelectionTests {
    private static let schemes: [ColorScheme] = [.light, .dark]
    private static let contrasts: [ColorSchemeContrast] = [.standard, .increased]

    @Test func classicSelectedRowDrawsTheLightTint() {
        for scheme in Self.schemes {
            for contrast in Self.contrasts {
                let strength = ListLook.selectedStrength(scheme: scheme, contrast: contrast)
                #expect(ListLook.classic.rowBackground(isSelected: true, scheme: scheme, contrast: contrast)
                    == Color.accentColor.opacity(strength))
                #expect(strength <= ListLook.maxSelectedStrength)
            }
        }
    }

    @Test func selectionStrengthIsPinned() {
        #expect(ListLook.selectedStrength(scheme: .light, contrast: .standard) == 0.20)
        #expect(ListLook.selectedStrength(scheme: .light, contrast: .increased) == 0.30)
        #expect(ListLook.selectedStrength(scheme: .dark, contrast: .standard) == 0.30)
        #expect(ListLook.selectedStrength(scheme: .dark, contrast: .increased) == 0.30)
    }

    @Test func selectionIsStrongerThanAStatePill() {
        for scheme in Self.schemes {
            for contrast in Self.contrasts {
                #expect(ListLook.selectedStrength(scheme: scheme, contrast: contrast)
                    > RowTint.strength(scheme: scheme, contrast: contrast))
            }
        }
    }

    @Test func unselectedRowsKeepTheirBackground() {
        #expect(ListLook.classic.rowBackground(isSelected: false, scheme: .light, contrast: .standard) == nil)
        // « Doux » (#1221): the classic card takes its warm fill; the dense row stays clear and a selected row keeps its tint.
        let warm = Color(red: 0.98, green: 0.98, blue: 0.97)
        let classic = ListLook.classic.rowBackground(isSelected: false, scheme: .light, contrast: .standard, cardFill: warm)
        #expect(classic == warm)
        let dense = ListLook.dense.rowBackground(isSelected: false, scheme: .light, contrast: .standard, cardFill: warm)
        #expect(dense == DenseListLook.rowBackground)
        #expect(ListLook.dense.rowBackground(isSelected: false, scheme: .dark, contrast: .increased) == DenseListLook.rowBackground)
    }

    @Test func aSelectedRowKeepsItsStatePill() {
        #expect(TopicRowCues.accent(flag: nil, isSuperFavorite: true) == .superFavorite)
        #expect(MessageRowView.rowTint(isUnread: true) != nil)
    }

    /// #1679: the tap of a stack is the moment before the push, not a row that stays selected: a light press fill, not the tint; the
    /// split keeps the tint (#1347).
    @Test func aTappedRowOfAStackDrawsThePressFillAndASplitRowTheTint() {
        typealias Selection = ListLookRow.Selection
        #expect(Selection.of(isSelected: true, transient: true) == .pressed)
        #expect(Selection.of(isSelected: true, transient: false) == .tint)
        #expect(Selection.of(isSelected: false, transient: true) == .none)
        #expect(Selection.of(isSelected: false, transient: false) == .none)
    }

    /// What the themed row is given (#1679): the tint only for `.tint`, the press fill only for `.pressed`, neither for `.none`.
    @Test func theThemedRowIsGivenTheTintOrThePressFillNeverBoth() {
        typealias Selection = ListLookRow.Selection
        #expect(Selection.tint.themedFlags == (isSelected: true, isPressed: false))
        #expect(Selection.pressed.themedFlags == (isSelected: false, isPressed: true))
        #expect(Selection.none.themedFlags == (isSelected: false, isPressed: false))
    }

    /// The host decides, once: only `TabSplitWidth`'s compact class (the collapsed split) makes selection transient; the default
    /// everywhere else keeps the tint, so the sidebar root and the Duo's inner screen are unchanged.
    @Test func onlyTheCollapsedTabSplitMakesTheSelectionTransient() throws {
        #expect(EnvironmentValues().rowSelectionIsTransient == false)
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "SwiftHFR")
        let sources = try FileManager.default.subpathsOfDirectory(atPath: root.path).filter { $0.hasSuffix(".swift") }
        let setters = try sources.filter {
            try String(contentsOf: root.appending(path: $0), encoding: .utf8).contains(".environment(\\.rowSelectionIsTransient,")
        }
        #expect(setters == ["Root/RootNavigationView.swift"], "set by \(setters)")
        // And the modifier every `listLookRow` goes through reads the value (a rule nobody calls does nothing, round 2 of #1679).
        let look = try String(contentsOf: root.appending(path: "Common/ListLook.swift"), encoding: .utf8)
        let rowBody = try #require(look.range(of: "struct ListLookRow: ViewModifier")).upperBound
        #expect(look[rowBody...].contains("@Environment(\\.rowSelectionIsTransient)"))
        #expect(look[rowBody...].contains("Selection.of(isSelected: isSelected, transient: selectionIsTransient)"))
        #expect(look[rowBody...].contains("isPressed: selection.themedFlags.isPressed"), "the themed row is given the press fill")
    }
}
