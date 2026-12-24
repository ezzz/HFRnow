import Foundation
import Testing

/// #2054: an open MP has no « Marquer comme non lu », as legacy (`MessagesView.swift:5575-5607` @ 87fe0d1c); it is « Marquer non lu » in
/// the row's menu (`MPListView.swift:808-814`).
struct OpenConversationMenuSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    @Test func onlyTheRowsMenuMarksAnMPUnread() throws {
        let reader = Self.appSources.appending(path: "Reader")
        let files = try #require(FileManager.default.enumerator(at: reader, includingPropertiesForKeys: nil))
        var read = 0
        for case let url as URL in files where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            #expect(!text.contains("arkUnread") && !text.contains("arquer comme non lu"), "\(url.lastPathComponent)")
            read += 1
        }
        #expect(read > 20, "the reader's files were read: \(read)")
        let menu = try String(contentsOf: Self.appSources.appending(path: "Messages/MessageRowMenu.swift"), encoding: .utf8)
        #expect(menu.contains("\"Marquer non lu\""))
    }
}
