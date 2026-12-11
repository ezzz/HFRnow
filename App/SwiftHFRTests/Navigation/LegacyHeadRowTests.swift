import Foundation
import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing

/// #1847 (Legacy-look audit #1843, THEMES.md §3): under the Legacy theme the head rows of a topic list (« Sous-forum », the
/// « Tous / Favoris / Suivis / Lus » filter, the sign-in note) sit on legacy's elevated background with legacy's insets
/// (`MainWindow.swift:679-708` @ 87fe0d1c); a gallery theme keeps its own tokens.
@MainActor
struct LegacyHeadRowTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static func text(_ file: String) throws -> String {
        try String(contentsOf: appSources.appending(path: file), encoding: .utf8)
    }

    /// Legacy's vertical insets (`MainWindow.swift:679, 696, 707` @ 87fe0d1c): 8 pt picker, 10 pt filter, 6 pt note.
    @Test func legacyInsetsAreLegacys() {
        #expect(LegacyHeadRow.subforumInset == 8)
        #expect(LegacyHeadRow.filterInset == 10)
        #expect(LegacyHeadRow.noteInset == 6)
        #expect(LegacyHeadRow.sideInset == 16)
    }

    /// Legacy draws the elevated background; a gallery theme draws none of it (its `surface` rules).
    @Test func onlyLegacyHasAnElevatedHeadBackground() throws {
        #expect(ThemeAppearance.standard.legacyHeadBackground != nil)
        let theme = try #require(ThemeCatalog.bundled.themes.first { !$0.isLegacy })
        var appearance = ThemeAppearance.standard
        appearance.themeVariants = theme.variants
        #expect(appearance.legacyHeadBackground == nil)
    }

    /// The classic look only: the dense look has no cards, so its head rows keep the plain list's clear rows.
    @Test func theElevatedBackgroundIsForTheClassicLookOnly() throws {
        #expect(LegacyHeadRow.usesElevatedBackground(look: .classic, appearance: .standard))
        #expect(!LegacyHeadRow.usesElevatedBackground(look: .dense, appearance: .standard))
        let theme = try #require(ThemeCatalog.bundled.themes.first { !$0.isLegacy })
        var appearance = ThemeAppearance.standard
        appearance.themeVariants = theme.variants
        #expect(!LegacyHeadRow.usesElevatedBackground(look: .classic, appearance: appearance))
    }

    /// The three head rows go through `legacyHeadRow`, not the density margin alone, and the system's elevated colour is the source.
    @Test func theHeadRowsSetTheElevatedBackground() throws {
        let bar = try Self.text("Navigation/ForumScopeBar.swift")
        #expect(bar.contains(".legacyHeadRow(vertical: LegacyHeadRow.subforumInset)"), "the sub-forum row lost the head look")
        #expect(bar.contains(".legacyHeadRow(vertical: LegacyHeadRow.filterInset)"), "the filter row lost the head look")
        #expect(bar.contains(".legacyHeadRow(vertical: LegacyHeadRow.noteInset)"), "the note row lost the head look")
        let rule = try Self.text("Common/LegacyHeadRow.swift")
        #expect(rule.contains("tertiarySystemGroupedBackground"), "legacy's elevated colour is tertiarySystemGroupedBackground")
        #expect(rule.contains("listRowBackground("))
    }
}
