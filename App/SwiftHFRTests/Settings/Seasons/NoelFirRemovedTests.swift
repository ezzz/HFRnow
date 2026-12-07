import Foundation
@testable import SwiftHFR
import Testing

/// #1652 (operator, 2026-12-04): the snowy fir and its gift are gone from Noël soft and Noël abusé, with their « Sapin et cadeau »
/// switch and the composer marks that hid them; the snow, the drifts and Noël abusé's backdrop stay.
struct NoelFirRemovedTests {
    /// The app's sources, read from the test file's place in the repository.
    private static func appSources() throws -> [(path: String, text: String)] {
        let app = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR")
        let files = try #require(FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil))
        return try files.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }.map { url in
            (url.path, try String(contentsOf: url, encoding: .utf8))
        }
    }

    /// No layer, layout, switch or composer mark of the fir is left in the app.
    @Test func noFirIsDrawnAnywhere() throws {
        let sources = try Self.appSources()
        #expect(sources.count > 100, "the app's sources were not found")
        // `seasonalFir`: the key stays in the catalogue (HFRKit) so old stores decode, but the app never reads it again.
        for symbol in ["NoelFir", "Sapin et cadeau", "marksComposerOpen", "ComposerOpenMark", "showsFir", "firEnabled", "seasonalFir",
                       "hasOpenComposer", "sceneDisconnected"] {
            let users = sources.filter { $0.text.contains(symbol) }.map(\.path)
            #expect(users.isEmpty, "\(symbol) is still in \(users)")
        }
        let decorations = try #require(sources.first { $0.path.hasSuffix("Seasons/SeasonalDecorations.swift") })
        #expect(decorations.text.contains("NoelSnowLayer(") && decorations.text.contains("NoelBottomDrifts()"), "the snow stays")
    }
}
