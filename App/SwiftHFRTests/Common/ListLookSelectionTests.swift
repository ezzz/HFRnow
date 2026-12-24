@testable import SwiftHFR
import SwiftUI
import Testing

/// #2036: the open topic's row is legacy's solid accent rectangle with white texts, icons and capsule (`Common.swift:3371-3393,
/// 3668-3676` @ 87fe0d1c); a row a tap pushes from keeps the press fill (#1679).
@MainActor
struct ListLookSelectionTests {
    typealias Selection = ListLookRow.Selection

    private func fill(_ selection: Selection, card: Color? = nil) -> ListRowFill? {
        ListLookRow.fill(selection, scheme: .light, contrast: .standard, cardFill: card)
    }

    @Test func theOpenTopicsRowDrawsTheSolidRectangleOverItsCard() {
        let warm = Color(red: 0.18, green: 0.18, blue: 0.20)
        #expect(fill(.openTopic, card: warm) == ListRowFill(card: warm, showsOpenTopic: true))
        // Without a palette a fill is still set: nil would let the list draw its own selection.
        #expect(fill(.openTopic)?.showsOpenTopic == true)
        #expect(SelectedTopicRow.cornerRadius == 6 && SelectedTopicRow.edgeGap == 2)
    }

    @Test func everythingOnTheOpenTopicsRowIsWhite() {
        #expect(SelectedTopicRow.text == .white)
        #expect(SelectedTopicRow.secondaryText == .white.opacity(0.82))
        #expect(SelectedTopicRow.capsuleFill == .white.opacity(0.22))
        #expect(EnvironmentValues().isOnSelectedTopicRow == false)
    }

    @Test func anUnselectedRowKeepsItsBackground() {
        #expect(fill(.none) == nil)
        // Legacy's list palette (#1846): the card takes its fill.
        let warm = Color(red: 0.18, green: 0.18, blue: 0.20)
        #expect(fill(.none, card: warm) == ListRowFill(card: warm))
    }

    @Test func theSidebarKeepsALightDestination() {
        #expect(ListLook.destinationStrength(scheme: .light, contrast: .standard) == 0.20)
        #expect(ListLook.destinationStrength(scheme: .light, contrast: .increased) == 0.30)
        #expect(ListLook.destinationStrength(scheme: .dark, contrast: .standard) == 0.30)
        #expect(ListLook.destinationStrength(scheme: .dark, contrast: .increased) == 0.30)
        #expect(fill(.destination) == ListRowFill(card: Color.accentColor.opacity(0.20)))
    }

    /// #1679: the tap of a stack is the moment before the push, not a row that stays selected: a light press fill. A category's row
    /// always pushes, in the split too, and legacy never marks it.
    @Test func onlyATopicOpenBesideTheListIsMarked() {
        #expect(Selection.of(isSelected: true, transient: false) == .openTopic)
        #expect(Selection.of(isSelected: true, transient: true) == .pressed)
        #expect(Selection.of(isSelected: true, transient: false, role: .category) == .pressed)
        #expect(Selection.of(isSelected: true, transient: false, role: .destination) == .destination)
        for role in [ListLookRow.Role.topic, .category, .destination] {
            #expect(Selection.of(isSelected: false, transient: true, role: role) == .none)
            #expect(Selection.of(isSelected: false, transient: false, role: role) == .none)
        }
    }

    /// Every text, icon, capsule and state pill of a row reads the mark (`Common.swift:3371-3393, 3670-3684`).
    @Test(arguments: [
        "Common/TitledInfoRow.swift": 2, "Navigation/LegacyRowCues.swift": 7, "Common/RowTint.swift": 2
    ])
    func theRowsPartsReadTheMark(file: String, uses: Int) throws {
        let text = try String(contentsOf: Self.sources.appending(path: file), encoding: .utf8)
        #expect(text.components(separatedBy: "isOnSelectedTopicRow").count - 1 >= uses, "\(file)")
    }

    private static let sources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "SwiftHFR")

    /// The host decides, once: only `TabSplitWidth`'s compact class (the collapsed split) makes selection transient; the default
    /// everywhere else marks the open topic's row (the sidebar root, the Duo's inner screen).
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
        #expect(look[rowBody...].contains("Selection.of(isSelected: isSelected, transient: selectionIsTransient, role: role)"))
        #expect(look[rowBody...].contains(".environment(\\.isOnSelectedTopicRow, selection == .openTopic)"))
    }
}
