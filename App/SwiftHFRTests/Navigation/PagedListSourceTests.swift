import Foundation
import Testing

/// #1543: the two row lists page, say they are empty and frame their screen through one implementation each. A twin written
/// again in a list's own file fails here (the pager of the Messages list and the topic lists were twins before).
struct PagedListSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static func text(_ file: String) throws -> String {
        try String(contentsOf: appSources.appending(path: file), encoding: .utf8)
    }

    @Test func thePagerOfTheRowListsIsBuiltOnceInPagedList() throws {
        let files = [
            "Navigation/TopicListView.swift", "Messages/MessageListView.swift",
            "Navigation/TopicListModel.swift", "Messages/MessageListModel.swift"
        ]
        for file in files {
            #expect(!(try Self.text(file)).contains("PagerToolbar("), "\(file) builds its own pager: use PagedList.pager")
        }
        #expect(try Self.text("Navigation/PagedList.swift").contains("PagerToolbar("))
    }

    @Test func theModelsKeepNoMoveOfTheirOwn() throws {
        for file in ["Navigation/TopicListModel.swift", "Messages/MessageListModel.swift"] {
            let text = try Self.text(file)
            #expect(text.contains(": PagedList"), "\(file) conforms to PagedList")
            let moves = ["func goToNextPage", "func goToPreviousPage", "func goToFirstPage", "func goToLastPage", "func goToPage"]
            for move in moves + ["func perform("] {
                #expect(!text.contains(move), "\(file) redefines \(move)")
            }
        }
    }

    @Test func theRowListsUseTheSharedStateRowsAndScaffold() throws {
        for file in ["Navigation/TopicListView.swift", "Messages/MessageListView.swift"] {
            let text = try Self.text(file)
            #expect(text.contains("ListStateRowView("), "\(file) shows its failure and empty rows through ListStateRow")
            #expect(text.contains(".listScreenHead(") && text.contains(".listScreenFooter("), "\(file) frames its screen with ListScreen")
            #expect(!text.contains("ScreenStateView("), "\(file) draws a full-screen state legacy's lists lack (#1309)")
        }
        let forums = try Self.text("Navigation/ForumListView.swift")
        #expect(forums.contains(".sceneAwareListLoad("))
        #expect(!forums.contains(".pagerBar("), "the categories list has no pager: it must not carry the bar's scroll tracking")
        #expect(!(try Self.text("Navigation/ListScreen.swift")).contains(".pagerBar("), "the pager stays the paged lists' own")
    }
}
