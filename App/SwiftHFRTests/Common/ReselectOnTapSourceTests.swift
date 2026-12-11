import Foundation
import Testing

/// #1852: a row of a list column writes its selection on tap (`.reselectOnTap(`), because `List(selection:)` is not guaranteed to
/// write an unchanged one and the Duo's portrait split closes its list column on every selection, the open topic included.
struct ReselectOnTapSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    @Test(arguments: ["Navigation/TopicListView.swift", "Messages/MessageListView.swift"])
    func aListRowReselectsOnTapBeforeItsTag(file: String) throws {
        let text = try String(contentsOf: Self.appSources.appending(path: file), encoding: .utf8)
        let hook = try #require(text.range(of: ".reselectOnTap("), "\(file) must call .reselectOnTap(")
        let tag = try #require(text.range(of: ".tag("))
        #expect(hook.lowerBound < tag.lowerBound, "\(file): .reselectOnTap( goes before .tag(")
    }
}
