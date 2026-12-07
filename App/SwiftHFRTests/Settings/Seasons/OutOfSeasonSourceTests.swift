import Foundation
import Testing

/// #1600: one rule says whether a seasonal overlay may still play. `OneShotOverlay.dropIfOutOfSeason` is the rule of a payload
/// that waits; the scheduler's activation and the layers' watch both go through `SeasonalThemeModel.dropOutOfSeason`. A new
/// season gets its entry in those, not a copy of the rule.
struct OutOfSeasonSourceTests {
    private static let seasons = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR/Settings/Seasons")

    private static func sources() throws -> [(file: String, text: String)] {
        try FileManager.default.contentsOfDirectory(atPath: seasons.path).filter { $0.hasSuffix(".swift") }.sorted().map {
            ($0, try String(contentsOf: seasons.appending(path: $0), encoding: .utf8))
        }
    }

    @Test func theOverlayRuleIsDefinedOnceAndNoOldEntryPointRemains() throws {
        let all = try Self.sources()
        for (file, text) in all {
            #expect(!text.contains("dropWhileWaiting"), "\(file) still has the old waiting-overlay rule")
            #expect(!text.contains("inSeason: Bool = true"), "\(file) gives start() a second out-of-season entry point")
        }
        // The rule written again by hand: a condition on « not playing » outside the overlay's own file.
        for (file, text) in all where file != "OneShotOverlay.swift" {
            let copy = text.firstMatch(of: /!\s*[\w.]*\bisPlaying\b(?!\s*\()/.wordBoundaryKind(.simple))
            #expect(copy == nil, "\(file) tests « not playing » itself")
        }
        let definitions = all.filter { $0.text.contains("func dropIfOutOfSeason(") }.map(\.file)
        #expect(definitions == ["OneShotOverlay.swift"])
    }

    @Test func everySeasonAsksTheOneRule() throws {
        let all = Dictionary(uniqueKeysWithValues: try Self.sources())
        let fete = try #require(all["FeteNationaleModel.swift"])
        #expect(fete.components(separatedBy: "dropIfOutOfSeason(").count - 1 == 2, "activation and start of the Fête nationale")
        let scheduler = try #require(all["SeasonalThemeModel.swift"])
        #expect(scheduler.contains("packing.overlay.dropIfOutOfSeason("))
        // The activation and the layers' watch share one function: the packing and the arrival are dropped in one place.
        #expect(scheduler.components(separatedBy: "dropOutOfSeason(").count - 1 == 3, "definition + activation + watch")
        #expect(scheduler.contains("static let watchedFamilies"), "the Noël difference is a parameter of the rule")
    }
}
