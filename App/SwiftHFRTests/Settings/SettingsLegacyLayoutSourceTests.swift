import Foundation
import Testing

/// #1903: Réglages is legacy's (`HFRswift/Swift/AppSettingsView.swift:374-596` @ 87fe0d1c): its sections in its order, the rows of
/// « Général » and « Sujets » in its order, and no setting legacy lacks. Read from the source of the form, whose rows are built from
/// models and cannot be listed without a hosted view.
struct SettingsLegacyLayoutSourceTests {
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
        let end = rest.range(of: "ThemeSettingsSection()")?.lowerBound ?? rest.range(of: "ThemedSection(")?.lowerBound
        return String(rest[..<(end ?? rest.endIndex)])
    }

    /// Whether `marks` appear in `text`, each once, in that order.
    private static func expectInOrder(_ marks: [String], in text: String, _ what: String) throws {
        let positions = try marks.map { try #require(text.range(of: $0), "\(what) lacks \($0)").lowerBound }
        for mark in marks {
            #expect(text.ranges(of: mark).count == 1, "\(what) holds \(mark) more than once")
        }
        #expect(positions == positions.sorted(), "\(what) is not in legacy's order")
    }

    /// Legacy's body (`:586-596`): Général, Thème, Sujets, Filtrer les posts, Notifications MP, Stockage MP, Maintenance, À propos.
    @Test func theSectionsAreLegacysInItsOrder() throws {
        try Self.expectInOrder([
            "ThemedSection(\"Général\")", "ThemeSettingsSection()", "ThemedSection(\"Sujets\")", "ThemedSection(\"Filtrer les posts\")",
            "MPNotificationSettingsSection(", "MPStorageSettingsSection(", "MaintenanceSection(", "ThemedSection(\"À propos\")"
        ], in: try Self.source(), "Réglages")
    }

    /// `generalSection` (`:374-418`): Écran de démarrage … Icône, the text size a picker of legacy's four steps.
    @Test func generalHoldsLegacysRowsInItsOrder() throws {
        let general = try Self.section("Général", in: try Self.source())
        try Self.expectInOrder([
            "\"Écran de démarrage\"", "\"Favoris\"", "\"Favoris triés par catégories\"", "\"Actualisation automatique des favoris\"",
            "\"Mode compact\"", "\"Réduire la tab bar au scroll\"", "Picker(\"Taille du texte\"", "\"Retours haptiques\"",
            "\"Rotation d’écran\"", "DefaultBrowserRow(", "AppIconPickerRow("
        ], in: general, "« Général »")
    }

    /// `topicsSection` (`:468-511`): Style des messages … Afficher les signatures, a picker Oui / Non.
    @Test func topicsHoldsLegacysRowsInItsOrder() throws {
        let topics = try Self.section("Sujets", in: try Self.source())
        try Self.expectInOrder([
            "\"Style des messages\"", "\"Masquer les pseudos blacklistés\"", "\"Swipe changement de page\"", "Picker(\"Bouton +\"",
            "\"Liste noire\"", "\"Liste blanche\"", "Picker(\"Afficher les signatures\""
        ], in: topics, "« Sujets »")
    }

    /// #2056: no ⓘ and no explanation to unfold; « Désactivé : navigateur intégré » is written under its row
    /// (`AppSettingsView.swift:402-409, 481-485, 516-520` @ 87fe0d1c).
    @Test func noRowHasAnInfoButton() throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "SwiftHFR/Settings")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        #expect(!files.isEmpty)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(!text.contains("info.circle"), "\(file.lastPathComponent) draws an ⓘ")
        }
        let row = try String(contentsOf: folder.appending(path: "DefaultBrowserRow.swift"), encoding: .utf8)
        #expect(row.contains("Text(\"Navigateur par défaut\")") && row.contains("Text(\"Désactivé : navigateur intégré\")"))
        let filter = try Self.section("Filtrer les posts", in: try Self.source())
        #expect(filter.contains("Picker(\"Minimum de citations\""))
    }

    /// The sections and rows legacy's Réglages does not have (#1903; scripts/parity_guard.json keeps their types out).
    @Test func noSettingLegacyLacks() throws {
        let text = try Self.source()
        for gone in ["\"Affichage\"", "Afficher les sections repliées", "\"Vidéos\"", "Slider(", "\"Comptes\"", "\"Sécurité\""] {
            #expect(!text.contains(gone), "Réglages still holds \(gone)")
        }
    }
}
