import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// #1833: Réglages › Thème reads Legacy first (its theme, the import, its own options), then Swift on its own, Rétro and OG Web,
/// and « Thèmes de saison » last, with the two toggles all year.
@MainActor
struct ThemeScreenSectionsTests {
    @Test func classiquesIsSplitSoLegacyAndSwiftStandAlone() {
        let groups = ThemeGallery.groups(of: ThemeCatalog.bundled.galleryFamilies)
        #expect(groups.map(\.title) == ["Legacy", "Swift", "Rétro", "OG Web"])
        #expect(groups[0].themes.map(\.id) == ["legacy"])
        #expect(groups[1].themes.map(\.id) == ["swift"])
        #expect(groups[2].themes.count >= 1)
    }

    private static func source(_ file: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Settings/\(file)")
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test func theScreenOrdersLegacySwiftThenSeasonsLast() throws {
        let text = try Self.source("ThemeSettingsView.swift")
        let marks = [
            "ThemedSection(\"Legacy\")", "LegacySettingsImportRow()", "ThemeGallery(scope: .others)",
            "SeasonalThemesSection(model: seasonal)"
        ]
        let positions = try marks.map { try #require(text.range(of: $0), "missing \($0)").lowerBound }
        #expect(positions == positions.sorted())
        #expect(!text.contains("if seasonal.isSelectable {"), "the seasonal section shows all year")
    }

    @Test func theSeasonalPickIsInSeasonOnlyAndTheTogglesStay() throws {
        let text = try Self.source("Seasons/SeasonalThemesSection.swift")
        let pick = try #require(text.range(of: "if model.isSelectable {")).lowerBound
        let autoToggle = try #require(text.range(of: "Toggle(\"Thèmes de saison automatiques\"")).lowerBound
        let animations = try #require(text.range(of: "Toggle(\"Animations de saison\"")).lowerBound
        #expect(pick < autoToggle && autoToggle < animations)
    }
}
