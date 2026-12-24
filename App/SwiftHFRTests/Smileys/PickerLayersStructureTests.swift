import Foundation
import Testing

/// #1177 (HIG › Sheets: one sheet at a time; › Accessibility: a button besides the swipe): the smiley detail is legacy's card inside
/// the panel (#545), the GIF confirmation is pushed in its panel's stack, never a third sheet over the composer. The views have no
/// unit seam; this guards their wiring, and the device check (#893) the result.
struct PickerLayersStructureTests {
    private func source(_ path: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/\(path)")
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// Legacy's card over the dimmed panel (`AnswerView.swift:2106-2142, 2458-2615` @ 87fe0d1c, #545), with its close button.
    @Test func theSmileyDetailIsLegacysCardInThePanel() throws {
        let text = try source("Smileys/SmileyPickerView.swift")
        #expect(text.contains(".overlay { SmileyDetailLayer(model: model, requireAll: requireAll) }"))
        #expect(!text.contains(".navigationDestination(") && !text.contains(".sheet("), "no other layer over the smiley panel")
        let card = try source("Smileys/SmileyDetailCard.swift")
        #expect(card.contains("Color.black.opacity(0.22)"))
        #expect(card.contains(".glassEffect(.regular, in: .rect(cornerRadius: 24))"))
        #expect(card.contains(".shadow(color: .black.opacity(0.18), radius: 18, y: 10)"))
        #expect(card.contains(".accessibilityLabel(\"Fermer\")"))
    }

    @Test func theGifConfirmationIsPushedNotPresented() throws {
        let text = try source("Composer/Gif/GifPickerView.swift")
        #expect(text.contains(".navigationDestination(isPresented: isConfirming)"))
        #expect(!text.contains(".sheet(item: $model.selected)"))
        // The confirmation has no stack of its own: it lives in the panel's.
        let confirmation = try #require(text.range(of: "private struct GifConfirmationView"))
        #expect(!text[confirmation.lowerBound...].contains("ThemedNavigationStack {"))
    }

    // MARK: Search bar at the bottom (#1684, #1692)

    /// The field is a bottom bar again, as legacy (reverses #600): no `.searchable` in the navigation bar.
    @Test func theSmileySearchFieldIsABottomBarNotTheNavigationBar() throws {
        let text = try source("Smileys/SmileyPickerView.swift")
        #expect(!text.contains(".searchable("))
        #expect(!text.contains("onSubmit(of: .search)"))
        let bar = try #require(text.range(of: ".safeAreaBar(edge: .bottom, spacing: 0)"))
        #expect(text[bar.lowerBound...].contains("SmileySearchBar("))
        // On screen at rest (#1684): the bar's condition is the model's search alone, never the field's focus or the results.
        let placed = try #require(text.range(of: "SmileySearchBar(", range: bar.lowerBound..<text.endIndex))
        let condition = String(text[bar.upperBound..<placed.lowerBound])
        let conditional = ["isSearching", "searchPresented", "searchFocused"].contains { condition.contains($0) }
        #expect(!conditional, "\(condition)")
        #expect(try source("Smileys/SmileySearchBar.swift").contains("TextField(\"Rechercher un smiley…\""))
    }

    /// « Tous les mots clés » sits under the field (so between the field and the keyboard), and its storage is the key and the
    /// default of `SmileySearchOptions`, not a literal of the view's own.
    @Test func theAllKeywordsSwitchIsUnderTheFieldAndReadsTheSharedDefault() throws {
        let bar = try source("Smileys/SmileySearchBar.swift")
        let body = try #require(bar.range(of: "var body: some View"))
        let rest = bar[body.lowerBound...]
        let field = try #require(rest.range(of: "field\n"))
        let toggle = try #require(rest.range(of: "Toggle(\"Tous les mots clés\""))
        #expect(field.lowerBound < toggle.lowerBound)
        // The switch is drawn always, not inside a condition (it was missing at rest, #1684).
        let before = bar[..<toggle.lowerBound].split(separator: "\n", omittingEmptySubsequences: false).suffix(2)
        #expect(before.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("if ") }, "\(before)")
        let text = try source("Smileys/SmileyPickerView.swift")
        #expect(text.contains("@AppStorage(SmileySearchOptions.allKeywordsKey)"))
        #expect(text.contains("private var requireAll = SmileySearchOptions.allKeywordsDefault"))
        #expect(!text.contains("AnswerView.smileys.search.allKeywords\""))
    }

    /// #2055: the magnifier button after the field, off under three characters, and the suggestions above the field, over the catalogue
    /// only (`AnswerView.swift:2089-2094, 2215-2227` @ 87fe0d1c).
    @Test func theBarHasLegacysMagnifierAndTheSuggestionsAboveTheField() throws {
        let bar = try source("Smileys/SmileySearchBar.swift")
        let start = try #require(bar.range(of: "var body: some View"))
        let body = bar[start.lowerBound...]
        let chips = try #require(body.range(of: "if !search.isShowingResults, !search.suggestions.isEmpty { suggestionChips }"))
        let field = try #require(body.range(of: "field\n"))
        let magnifier = try #require(body.range(of: "circleButton(\"Rechercher\", symbol: \"magnifyingglass\")"))
        #expect(chips.lowerBound < field.lowerBound && field.lowerBound < magnifier.lowerBound)
        #expect(body[magnifier.lowerBound...].contains(".disabled(!search.canSearch)"))
    }

    /// #2055: legacy's smileys have no long press; the detail adds and removes the favourites.
    @Test func theSmileysHaveNoLongPressMenu() throws {
        let text = try source("Smileys/SmileyPickerView.swift")
        #expect(!text.contains(".contextMenu"))
    }

    // MARK: Cells on the system's card (#1683)

    /// A cell is drawn on `SmileyCellLook.fill`, not on the grey `.quaternary`, and the page is the sheet's own background (#545).
    @Test func theCellsUseTheThemedLookNotQuaternaryGrey() throws {
        let text = try source("Smileys/SmileyPickerView.swift")
        let cell = try #require(text.range(of: "private struct SmileyCell: View"))
        let body = String(text[cell.lowerBound...])
        #expect(body.contains(".background(Color(uiColor: look.fill)"))
        #expect(body.contains("look.edge"))
        #expect(!body.contains(".quaternary"))
        #expect(text.contains(".glassSheetBackground()") && !text.contains("GroupedBackground"))
    }
}
