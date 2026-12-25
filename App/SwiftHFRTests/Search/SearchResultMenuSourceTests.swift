import Foundation
import Testing

/// #2053: a search result offers the quick actions alone, as legacy (`ForumSearchView.swift:346-358` @ 87fe0d1c passes no
/// `extraContextMenu`): no super favourite, no removal.
struct SearchResultMenuSourceTests {
    @Test func aResultOffersNoFlagAction() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Search")
        for file in ["ForumSearchView.swift", "ForumSearchModel.swift", "SearchResultRow.swift"] {
            let text = try String(contentsOf: sources.appending(path: file), encoding: .utf8)
            #expect(!text.contains("TopicFlagButtons") && !text.contains("uperFavorite") && !text.contains("swipeActions"), "\(file)")
        }
        let view = try String(contentsOf: sources.appending(path: "ForumSearchView.swift"), encoding: .utf8)
        #expect(view.contains("TopicRowMenu(topic: topic, context: .globalSearch"))
    }
}
