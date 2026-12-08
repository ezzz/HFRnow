import Foundation
import Testing

/// #1551: the rows made of a title and a two-sided info line (topics, conversations, bookmarks, quality alerts) go through
/// `TitledInfoRow`, which owns the density, the accessibility stacking and the theme's meta colours. A row that draws its own info
/// line is the copy the #836 review found: the topic row's stacking written a second time next to the Messages row's.
struct TitledInfoRowSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    /// The files whose row is a title and an info line, relative to `App/SwiftHFR`.
    private static let rows = [
        "Navigation/LegacyTopicRowView.swift", "Messages/MessageRowView.swift", "MPStorage/BookmarksView.swift",
        "QualityAlerts/QualityAlertsView.swift"
    ]

    /// The lines that colour an info line by hand: the component's job.
    static func handColouredInfoLines(in text: String) -> [Int] {
        text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().compactMap { index, line in
            (line.contains(".themedMeta()") || line.contains(".themedCounter()")) ? index + 1 : nil
        }
    }

    @Test func detectsAHandColouredInfoLine() {
        #expect(Self.handColouredInfoLines(in: "Text(a)\n  .themedMeta()\nText(b).themedCounter()") == [2, 3])
        #expect(Self.handColouredInfoLines(in: "TitledInfoRow(title: a, info: b)").isEmpty)
    }

    @Test func everyTitleAndInfoRowUsesTheSharedComponent() throws {
        for file in Self.rows {
            let text = try String(contentsOf: Self.appSources.appending(path: file), encoding: .utf8)
            #expect(text.contains("TitledInfoRow("), "\(file) draws its own title and info line: use TitledInfoRow")
            #expect(Self.handColouredInfoLines(in: text).isEmpty, "\(file) colours an info line by hand: TitledInfoRow does")
        }
    }
}
