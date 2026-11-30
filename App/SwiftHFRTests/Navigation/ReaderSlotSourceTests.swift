import Foundation
import Testing

/// #1537: the rule « which reader is open for the selected row » lives in `ReaderSlot` only. The models and the hosts have no
/// unit seam for a copy of it, so this guards the source: no model declares its own reader, opening or generation again.
struct ReaderSlotSourceTests {
    private func source(_ path: String) throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/\(path)")
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test(arguments: [
        "Navigation/NavigationModel.swift", "Messages/MessageListModel.swift", "Search/ForumSearchModel.swift",
        "Settings/AboutModel.swift"
    ])
    func noModelDeclaresItsOwnReaderState(path: String) throws {
        let text = try source(path)
        for name in ["currentReader", "requestedOpening", "private(set) var readerGeneration"] {
            #expect(!text.contains(name), "\(path) declares its own `\(name)`: use ReaderSlot (#1537)")
        }
        #expect(text.contains("ReaderSlot<"), "\(path) holds no ReaderSlot")
    }

    @Test(arguments: ["Messages/MessageListModel.swift", "Search/ForumSearchModel.swift", "Navigation/NavigationModel.swift"])
    func aSelectionChangeGoesThroughTheSlot(path: String) throws {
        #expect(try source(path).contains("readerSlot.selectionChanged(to:"), "\(path): a new selection must drop the reader (#1533)")
    }
}
