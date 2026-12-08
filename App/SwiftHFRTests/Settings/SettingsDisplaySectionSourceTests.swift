import Foundation
import Testing

/// #1686: every display setting sits in one « Affichage » section right after « Général » (the Thème entry, the text size, compact
/// mode, the tab bar and the app icon), and nothing else moved. Read from the source of the form, whose rows are built from
/// models and cannot be listed without a hosted view.
struct SettingsDisplaySectionSourceTests {
    private static func source() throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Settings/SettingsView.swift")
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The text of the section titled `title`, up to the next `ThemedSection(` or the next section view of the form.
    private static func section(_ title: String, in text: String) throws -> String {
        let start = try #require(text.range(of: "ThemedSection(\"\(title)\")"), "no section « \(title) »")
        let rest = text[start.upperBound...]
        let end = rest.range(of: "ThemedSection(")?.lowerBound ?? rest.endIndex
        return String(rest[..<end])
    }

    @Test func theDisplaySettingsAreInOneSectionRightAfterGeneral() throws {
        let text = try Self.source()
        let display = try Self.section("Affichage", in: text)
        for row in [
            "SettingsDestination.theme.title", "TextSizeRow(general: general)", "\"Mode compact\"",
            "\"Réduire la tab bar au scroll\"", "SettingsDestination.icon.title"
        ] {
            #expect(display.contains(row), "« Affichage » lacks \(row)")
        }
        // The order the issue names: Thème, Taille du texte, Mode compact, Réduire la tab bar, Icône.
        let positions = try ["SettingsDestination.theme.title", "TextSizeRow", "\"Mode compact\"", "\"Réduire la tab bar au scroll\"",
                             "SettingsDestination.icon.title"].map { try #require(display.range(of: $0)).lowerBound }
        #expect(positions == positions.sorted(), "the rows of « Affichage » are in the issue's order")
        let general = try Self.section("Général", in: text)
        #expect(general.contains("DefaultBrowserRow"), "the other rows of « Général » stay")
        let moved = [
            "\"Mode compact\"", "TextSizeRow", "\"Réduire la tab bar au scroll\"", "SettingsDestination.icon", "SettingsDestination.theme"
        ]
        for row in moved {
            #expect(!general.contains(row), "« Général » still holds \(row)")
        }
        let generalStart = try #require(text.range(of: "ThemedSection(\"Général\")")).lowerBound
        let displayStart = try #require(text.range(of: "ThemedSection(\"Affichage\")")).lowerBound
        let filterStart = try #require(text.range(of: "ThemedSection(\"Filtrer les posts\")")).lowerBound
        #expect(generalStart < displayStart && displayStart < filterStart, "« Affichage » comes right after « Général »")
        #expect(!text.contains("ThemedSection(\"Thème\")"), "the « Thème » section is gone: its row is in « Affichage »")
    }
}
