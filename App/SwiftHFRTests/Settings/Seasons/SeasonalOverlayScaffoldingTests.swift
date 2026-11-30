import Foundation
import Testing

/// #1542 (family X of #836): the scaffolding of a seasonal overlay (scene id, window, keyboard, scene phase) is written once in
/// `SceneScreenWatch.swift`, and the one-shot state once in `OneShotOverlay.swift`. A layer that declares its own keyboard
/// observer, scene id or `activeScenes` is a new copy: use `sceneScreenWatch` and `OneShotOverlay` (AGENTS.md §4).
struct SeasonalOverlayScaffoldingTests {
    private static let seasons = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
        .appending(path: "SwiftHFR/Settings/Seasons")

    private func sources() throws -> [(name: String, text: String)] {
        try FileManager.default.contentsOfDirectory(at: Self.seasons, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
            .map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) }
    }

    @Test func onlyTheSharedWatchObservesTheKeyboard() throws {
        let owners = try sources().filter { $0.text.contains("UIResponder.keyboard") }.map(\.name)
        #expect(owners == ["SceneScreenWatch.swift"], "keyboard observers outside the shared watch: \(owners)")
    }

    @Test func everySeasonLayerFollowsItsSceneThroughTheSharedWatch() throws {
        for layer in ["NoelPackingLayer", "FeteNationaleLayer", "NoelCrossingLayer", "SeasonalArrivalAlert"] {
            let text = try #require(sources().first { $0.name == "\(layer).swift" }).text
            #expect(!text.contains("WindowReader("), "\(layer) reads the window itself")
            #expect(!text.contains("\\.scenePhase"), "\(layer) reads the scene phase itself")
            #expect(!text.contains("keyboardVisible"), "\(layer) keeps its own keyboard flag")
            #expect(text.contains(".sceneScreenWatch("), "\(layer) does not use sceneScreenWatch")
            #expect(text.contains("SceneScreen()"), "\(layer) has no SceneScreen")
        }
    }

    @Test func onlyTheOneShotOverlayCountsActiveScenes() throws {
        // The crossing model counts foreground time with its scenes: its own rule, not a one-shot overlay.
        let owners = try sources().filter { $0.text.contains("activeScenes") }.map(\.name).sorted()
        #expect(owners == ["NoelCrossingModel.swift", "OneShotOverlay.swift"], "a model keeps its own scene set: \(owners)")
    }
}
