import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing

/// #1852: on the Duo's inner screen in portrait a selection closes the list column, as legacy `selectTopic`.
@MainActor
struct DuoSelectionTests {
    // MARK: A selection closes the list column, the topic already open included (`selectTopic`, `:2213-2217` @ 87fe0d1c, #1852)

    @Test func aTapOnTheOpenTopicChangesTheLayoutAndClosesTheColumn() {
        let open = DuoSplitColumns.Layout(detailOnlyTopic: true, topic: "t1", destination: .tab(.favorites), selections: 1)
        var tapped = open
        tapped.selections += 1
        #expect(open != tapped)
        // The user had reopened the column over the topic: the tap on that same topic brings the topic alone back.
        #expect(DuoSplitColumns.visibility(.all, detailOnlyTopic: true, wasDetailOnlyTopic: true, hasTopic: tapped.hasTopic) == .detailOnly)
    }

    @Test func choosingTheOpenTopicAgainCountsAsASelection() {
        let navigation = NavigationModel(dataSource: FakeDataSource())
        let topic = topicSummary(1)
        navigation.selectedTopic = topic
        let before = navigation.selectionCount
        navigation.selectedTopic = topic // What a tap on the highlighted row writes: an equal value.
        #expect(navigation.selectionCount == before + 1)
    }

    @Test func choosingTheOpenConversationAgainCountsAsASelection() {
        let messages = MessageListModel(source: FakePrivateMessages(), isLoggedIn: { true })
        let before = messages.selectionCount
        messages.selected = messages.selected
        #expect(messages.selectionCount == before + 1)
    }
}
