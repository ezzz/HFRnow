import Foundation
import Testing

/// #1616 (THEMES.md §4 rule 8): the snow is independent of the scroll, and it costs the main thread nothing per frame. A scroll
/// report that feeds the snow, or a timeline that redraws it, would bring back both the freeze and the jump on resume.
struct NoelSnowSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static func code(_ file: String) throws -> String {
        let text = try String(contentsOf: appSources.appending(path: file), encoding: .utf8)
        return text.split(separator: "\n", omittingEmptySubsequences: false)
            .filter { !$0.drop { $0 == " " }.hasPrefix("//") }
            .joined(separator: "\n")
    }

    @Test func theSnowLayerReadsNoScrollAndRedrawsNoFrame() throws {
        for file in ["Settings/Seasons/SeasonalDecorations.swift", "Settings/Seasons/SnowEmitterView.swift"] {
            let text = try Self.code(file)
            #expect(!text.contains("scroll") && !text.contains("Scroll"), "\(file) reads a scroll")
            #expect(!text.contains("TimelineView") && !text.contains("Canvas"), "\(file) redraws the flakes on the main thread")
        }
        #expect(try Self.code("Settings/Seasons/SnowEmitterView.swift").contains("CAEmitterLayer"))
    }

    @Test func noScreenReportsItsScrollToTheSnow() throws {
        let root = Self.appSources.standardizedFileURL.path
        let enumerator = try #require(FileManager.default.enumerator(at: Self.appSources, includingPropertiesForKeys: nil))
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let file = String(url.standardizedFileURL.path.dropFirst(root.count + 1))
            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(!text.contains("SeasonalScrollActivity") && !text.contains("seasonalScrollTracking"), "\(file)")
        }
    }
}
