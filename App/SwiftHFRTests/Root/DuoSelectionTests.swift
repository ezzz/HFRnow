import HFRModels
import HFRStorage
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

    private func root(initial: SidebarDestination) -> RootModel {
        let source = FakeDataSource()
        let forums = ForumListModel(dataSource: source)
        return RootModel(
            forums: forums,
            categories: NavigationModel(dataSource: source, forums: forums, startupSource: RootModel.categoriesStartupSource),
            favorites: NavigationModel(dataSource: source, forums: forums, startupSource: TopicSource(mode: .flagsAndFavorites)),
            messages: MessageListModel(source: FakePrivateMessages()),
            store: InMemorySettingsStore(), initial: initial
        )
    }

    @Test func aTapOnTheRowWritesTheSelectionAgain() {
        let writes = WriteCounter()
        let selection = Binding<Int?>(get: { 1 }, set: { _ in writes.count += 1 })
        ReselectOnTap.apply(1, to: selection)
        #expect(writes.count == 1)
    }

    @Test func theSelectionCountFollowsTheDestinationAndTheLayoutCarriesIt() {
        let model = root(initial: .tab(.favorites))
        let topic = topicSummary(1)
        func layout() -> DuoSplitColumns.Layout { DuoSplitColumns.Layout(model: model, detailOnlyTopic: true) }
        model.favorites.selectedTopic = topic
        let first = layout()
        model.favorites.selectedTopic = topic
        #expect(model.splitSelectionCount == first.selections + 1)
        #expect(layout() != first)
        #expect(first.selections > 0)

        model.selectedDestination = .tab(.categories)
        let categories = model.splitSelectionCount
        model.categories.selectedTopic = topic
        #expect(model.splitSelectionCount == categories + 1)

        model.selectedDestination = .tab(.messages)
        let messages = model.splitSelectionCount
        model.messages.selected = model.messages.selected
        #expect(model.splitSelectionCount == messages + 1)
    }

    @Test func aPlusOpeningIsASelection() {
        let model = root(initial: .plus(.bookmarks))
        let target = ReaderTarget(source: .topic(TopicID(category: .forum(13), topic: 7)))
        let reader = TopicReaderModel(target: target, title: "Bookmark", source: FakeTopicPages())
        let before = model.splitSelectionCount
        model.openInDetail(reader, for: .bookmarks)
        model.openInDetail(reader, for: .bookmarks)
        #expect(model.splitSelectionCount == before + 2)
    }
}

/// Counts the writes of a `Binding`, whose closures are `@Sendable`.
private final class WriteCounter: @unchecked Sendable {
    var count = 0
}
