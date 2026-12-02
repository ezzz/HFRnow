import Foundation
import Testing

/// #1631: the sidebar root's splits are `.balanced`, as legacy (`MainWindow.swift:1863, 1873` @ 87fe0d1c), so opening the sidebar
/// pushes the list aside instead of covering it (the automatic style overlays it on the Duo's landscape inner screen).
struct SidebarSplitStyleSourceTests {
    private static let file = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR/Root/RootSidebarView.swift")

    static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    @Test func everySplitOfTheSidebarRootIsBalanced() throws {
        let text = try String(contentsOf: Self.file, encoding: .utf8)
        let splits = Self.count(of: "NavigationSplitView(", in: text)
        #expect(splits == 2)
        #expect(Self.count(of: ".navigationSplitViewStyle(.balanced)", in: text) == splits)
        #expect(!text.contains(".navigationSplitViewStyle(.prominentDetail)"))
        #expect(!text.contains(".navigationSplitViewStyle(.automatic)"))
    }
}
