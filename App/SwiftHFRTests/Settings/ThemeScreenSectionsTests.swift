import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// #1833: Réglages › Thème reads Legacy first (its theme, the import, its own options), then Swift on its own, Rétro and OG Web
/// (#1899 removed the seasonal section, which came last).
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

    @Test func theScreenOrdersLegacyThenTheOthers() throws {
        let text = try Self.source("ThemeSettingsView.swift")
        let marks = ["ThemedSection(\"Legacy\")", "ThemeGallery(scope: .others)"]
        let positions = try marks.map { try #require(text.range(of: $0), "missing \($0)").lowerBound }
        #expect(positions == positions.sorted())
    }
}
