import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

private func pageOf(_ threads: [PrivateMessageThread], page: Int, last: Int) -> PrivateMessageListPage {
    PrivateMessageListPage(
        threads: threads,
        navigation: PageNavigation(
            current: page, last: last, nextPath: page < last ? "/next" : nil, previousPath: page > 1 ? "/prev" : nil
        )
    )
}

// The suite limit is a backstop for a hang only: on a loaded simulator it measures the shared main-actor queue (#366).
/// The Messages list is one list, as legacy's `MPListView` @ 87fe0d1c: no « Tous / MP / MP multiples » switch, no search
/// past the page asked for (#1937).
@MainActor @Suite(.timeLimit(.minutes(5)))
struct MessageListOneListTests {
    @Test func everyRowOfThePageShowsInPageOrder() async {
        let source = FakePrivateMessages()
        source.handler = { page in
            pageOf([messageThread(1, group: true), messageThread(2), messageThread(3, group: true)], page: page, last: 1)
        }
        let model = MessageListModel(source: source, isLoggedIn: { true })
        await model.onAppear()
        #expect(model.visibleThreads == model.loader.value?.threads)
        #expect(model.visibleThreads.map(\.summary.topicID?.topic) == [1, 2, 3])
        #expect(source.requests == [1])
    }

    @Test func everyMoveLoadsExactlyThePageAskedFor() async {
        let source = FakePrivateMessages()
        source.handler = { page in pageOf(page == 1 ? [messageThread(1)] : [], page: page, last: 4) }
        let model = MessageListModel(source: source, isLoggedIn: { true })
        await model.onAppear()
        await model.goToNextPage()
        // Page 2 is empty: it is shown as it is, nothing is searched past it.
        #expect(source.requests == [1, 2])
        #expect(model.currentPage == 2 && model.visibleThreads.isEmpty)
        await model.perform(.next)
        #expect(source.requests == [1, 2, 3])
    }

    @Test func aSentMessageReloadsPageOneAndOpensItsThread() async {
        let source = FakePrivateMessages()
        source.handler = { page in pageOf([messageThread(1, group: true), messageThread(5)], page: page, last: 4) }
        let model = MessageListModel(source: source, isLoggedIn: { true })
        await model.onAppear()
        await model.newMessageDidClose(.sent(newMessageConfirmed), subject: "Sujet 5")
        #expect(source.requests == [1, 1])
        #expect(model.selected?.summary.topicID?.topic == 5)
        #expect(model.visibleThreads.contains { $0.id == model.selected?.id })
    }
}
