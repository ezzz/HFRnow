import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Foundation
import Testing

/// #1872: a detail placeholder is never shown alone, full width, with the list column hidden. The detail « has content » only when
/// its view shows a reader (`RootModel.splitDetailTopic`), and `DuoSplitColumns.visibility` brings the list back otherwise
/// (legacy `ensureVisibleIPadListIfNeeded`, `MainWindow.swift:2281-2290`;
/// `onChange(of: activeTopicTarget?.id)`, `:1750-1754` @ 87fe0d1c).
@MainActor
struct SplitPlaceholderTests {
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

    /// A row whose link names no page: what a conversation or topic row with an unrecognised path is.
    private func unopenable() -> TopicSummary { TopicSummary(topicID: nil, title: "No page", path: "/not-a-topic-page") }

    private func conversation(_ summary: TopicSummary) -> PrivateMessageThread {
        PrivateMessageThread(summary: summary, interlocutors: ["user1"], isGroup: false)
    }

    /// What the Duo portrait split does with the topic alone on screen, after `layout` became the model's.
    private func portraitVisibility(_ layout: DuoSplitColumns.Layout) -> NavigationSplitViewVisibility {
        DuoSplitColumns.visibility(.detailOnly, detailOnlyTopic: true, wasDetailOnlyTopic: true, hasTopic: layout.hasTopic)
    }

    // MARK: The state of the screenshot: a conversation selected whose row names no page

    @Test func aSelectedConversationWithNoPageIsNotAnOpenDetail() {
        let model = root(initial: .tab(.messages))
        model.messages.selected = conversation(unopenable())
        #expect(model.messages.selected != nil) // What `splitDetailTopic` used to read: a selection, with a placeholder on screen.
        #expect(model.splitDetailTopic == nil)
        // So the Duo portrait rule shows the list, never the placeholder alone.
        let layout = DuoSplitColumns.Layout(model: model, detailOnlyTopic: true)
        #expect(portraitVisibility(layout) == .doubleColumn)
    }

    @Test func aSelectedConversationWithAPageIsAnOpenDetail() {
        let model = root(initial: .tab(.messages))
        let summary = TopicSummary(topicID: TopicID(category: .privateMessages, topic: 3_207_033), title: "subject", path: "/p")
        model.messages.selected = conversation(summary)
        #expect(model.splitDetailTopic != nil)
    }

    // MARK: Every destination

    @Test func aTopicWithNoPageIsNotAnOpenDetailOfTheTopicTabs() {
        let model = root(initial: .tab(.categories))
        model.categories.selectedTopic = unopenable()
        #expect(model.splitDetailTopic == nil)
        model.selectedDestination = .tab(.favorites)
        model.favorites.selectedTopic = unopenable()
        #expect(model.splitDetailTopic == nil)
    }

    @Test func aTopicWithAPageIsAnOpenDetailOfTheTopicTabs() {
        let model = root(initial: .tab(.categories))
        model.categories.selectedTopic = topicSummary(1)
        #expect(model.splitDetailTopic != nil)
        model.selectedDestination = .tab(.favorites)
        #expect(model.splitDetailTopic == nil) // Nothing selected on that tab: its placeholder, so its list.
        model.favorites.selectedTopic = topicSummary(2)
        #expect(model.splitDetailTopic != nil)
    }

    @Test func aPlusEntryShowsAPlaceholderUntilItsRowOpensAReader() {
        let model = root(initial: .plus(.bookmarks))
        #expect(model.splitDetailTopic == nil)
        let target = ReaderTarget(source: .topic(TopicID(category: .forum(13), topic: 7)))
        model.openInDetail(TopicReaderModel(target: target, title: "Bookmark", source: FakeTopicPages()), for: .bookmarks)
        #expect(model.splitDetailTopic != nil)
        model.closeDetail(for: .bookmarks)
        #expect(model.splitDetailTopic == nil)
    }

    @Test func noSelectionIsNoDetailOnAnyDestination() {
        let all: [SidebarDestination] = [.tab(.categories), .tab(.favorites), .tab(.messages), .plus(.bookmarks), .plus(.qualityAlerts)]
        for destination in all {
            let model = root(initial: destination)
            #expect(model.splitDetailTopic == nil, "\(destination)")
            let layout = DuoSplitColumns.Layout(model: model, detailOnlyTopic: true)
            #expect(portraitVisibility(layout) == .doubleColumn)
        }
    }

    // MARK: Emptied detail, destination change

    @Test func aSelectionDroppedBringsTheListBack() {
        let model = root(initial: .tab(.messages))
        let summary = TopicSummary(topicID: TopicID(category: .privateMessages, topic: 1), title: "subject", path: "/p")
        model.messages.selected = conversation(summary)
        #expect(model.splitDetailTopic != nil)
        model.messages.selected = nil // A deleted conversation, an account change, a signed-out list.
        let layout = DuoSplitColumns.Layout(model: model, detailOnlyTopic: true)
        #expect(portraitVisibility(layout) == .doubleColumn)
    }

    @Test func aDestinationChangeBringsTheListBackOverAHideAll() {
        // The user hid every column over a topic (landscape, no Duo portrait rule); a destination change shows the new list.
        #expect(DuoSplitColumns.visibility(
            .detailOnly, detailOnlyTopic: false, wasDetailOnlyTopic: false, hasTopic: true, listChanged: true
        ) == .doubleColumn)
        // Without a change of destination the hide-all stays the user's choice.
        #expect(DuoSplitColumns.visibility(
            .detailOnly, detailOnlyTopic: false, wasDetailOnlyTopic: false, hasTopic: true, listChanged: false
        ) == .detailOnly)
        // A destination change never hides what the Duo portrait rule shows alone.
        #expect(DuoSplitColumns.visibility(
            .all, detailOnlyTopic: true, wasDetailOnlyTopic: true, hasTopic: true, listChanged: true
        ) == .detailOnly)
    }

    // MARK: The system's write of `.detailOnly` (Duo portrait, topic open, sidebar overlay, Messages tapped with no selection)

    private func ensured(
        _ current: NavigationSplitViewVisibility, hasTopic: Bool, _ destination: SidebarDestination, duoPortrait: Bool
    ) -> NavigationSplitViewVisibility {
        DuoSplitColumns.listEnsured(current, hasTopic: hasTopic, destination: destination, listIsOverlay: duoPortrait)
    }

    @Test func aSystemWriteOfDetailOnlyOverAnEmptyDetailBringsTheListBackInDuoPortrait() {
        let model = root(initial: .tab(.messages))
        let layout = DuoSplitColumns.Layout(model: model, detailOnlyTopic: true)
        #expect(!layout.hasTopic)
        // The overlay closing writes `.detailOnly` into the binding; no layout change follows, so the binding itself is read.
        let destination = SidebarDestination.tab(.messages)
        #expect(ensured(.detailOnly, hasTopic: false, destination, duoPortrait: true) == .doubleColumn)
        #expect(ensured(.detailOnly, hasTopic: true, destination, duoPortrait: true) == .detailOnly)
        #expect(ensured(.all, hasTopic: false, destination, duoPortrait: true) == .all)
        #expect(ensured(.doubleColumn, hasTopic: false, destination, duoPortrait: true) == .doubleColumn)
    }

    @Test func aHideAllIsKeptOnAnIPadAndInLandscape() {
        for destination: SidebarDestination in [.tab(.messages), .tab(.categories), .plus(.bookmarks)] {
            #expect(ensured(.detailOnly, hasTopic: false, destination, duoPortrait: false) == .detailOnly)
        }
    }

    @Test func aDestinationWithoutAListKeepsDetailOnly() {
        for entry in PlusEntry.allCases where !entry.usesTopicList {
            #expect(!DuoSplitColumns.usesList(.plus(entry)), "\(entry)")
            #expect(ensured(.detailOnly, hasTopic: false, .plus(entry), duoPortrait: true) == .detailOnly)
        }
        #expect(DuoSplitColumns.usesList(.plus(.bookmarks)) && DuoSplitColumns.usesList(.plus(.qualityAlerts)))
        #expect(DuoSplitColumns.usesList(.tab(.categories)) && DuoSplitColumns.usesList(.tab(.favorites)))
    }

    // MARK: `ReaderSlot.hasReader` is the one « has a reader » rule

    @Test func theSlotKnowsWhetherAReaderCanBeBuiltWithoutBuildingOne() {
        let slot = ReaderSlot<String>(topicPages: FakeTopicPages())
        let opening = TopicOpening(target: ReaderTarget(source: .topic(TopicID(category: .forum(13), topic: 7))))
        #expect(!slot.hasReader(id: "a", default: { nil }))
        #expect(slot.hasReader(id: "a", default: { opening }))
        #expect(slot.model == nil)
        slot.open(id: "b", at: opening) // A row menu's page counts although the row's own link names none.
        #expect(slot.hasReader(id: "b", default: { nil }))
        _ = slot.reader(id: "c", title: "c", default: { opening })
        #expect(slot.hasReader(id: "c", default: { nil }))
    }

    // MARK: Wiring that pure rules cannot see

    @Test func theSplitRootReactsToTheVisibilityAndToTheDestination() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "SwiftHFR/Root/RootSidebarView.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        #expect(source.contains(".onChange(of: visibility) { _, _ in ensureVisibleList() }"))
        #expect(source.contains(".onChange(of: horizontalSizeClass) { _, _ in ensureVisibleList(always: true) }"))
        #expect(source.contains(".onChange(of: verticalSizeClass) { _, _ in ensureVisibleList(always: true) }"))
        #expect(source.contains(".onAppear { ensureVisibleList(always: true) }"))
        #expect(source.contains("visibility = DuoSplitColumns.visibility(visibility, from: old, to: new)"))
    }
}
