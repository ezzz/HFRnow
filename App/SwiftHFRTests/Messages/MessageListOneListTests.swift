import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

// The suite limit is a backstop for a hang only: on a loaded simulator it measures the shared main-actor queue (#366).
/// The Messages list is one list, as legacy's `MPListView` @ 87fe0d1c: no « Tous / MP / MP multiples » switch
/// (#1937).
@MainActor @Suite(.timeLimit(.minutes(5)))
struct MessageListOneListTests {
    @Test func everyRowOfThePageShowsInPageOrder() async {
        let source = FakePrivateMessages()
        source.handler = { _ in
            PrivateMessageListPage(threads: [messageThread(1, group: true), messageThread(2), messageThread(3, group: true)])
        }
        let model = MessageListModel(source: source, isLoggedIn: { true })
        await model.onAppear()
        #expect(model.visibleThreads == model.loader.value?.threads)
        #expect(model.visibleThreads.map(\.summary.topicID?.topic) == [1, 2, 3])
        #expect(source.requests == [1])
    }

    /// No pager over or under the list (`MPListView.swift:579-624` @ 87fe0d1c, #2054).
    @Test func theListHasNoPager() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Messages")
        for file in ["MessageListView.swift", "MessageListModel.swift"] {
            let text = try String(contentsOf: url.appending(path: file), encoding: .utf8)
            #expect(!text.contains("pagerBar(") && !text.contains("PagedList") && !text.contains("PagerToolbar"), "\(file)")
        }
    }
}
