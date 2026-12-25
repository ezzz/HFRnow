import HFRModels
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing

/// #2036: the split root's columns as legacy saves them (`HFRswiftIPadSplitColumnVisibilityV3`, `MainWindow.swift:1336-1342, 1378,
/// 1489-1562, 2114-2138, 2221-2241` @ 87fe0d1c).
@MainActor
struct SplitColumnsTests {
    private func root(_ store: InMemorySettingsStore, initial: SidebarDestination = .tab(.categories)) -> RootModel {
        let data = FakeDataSource()
        data.forumHandler = {
            ForumListPage(forums: [
                ForumCategory(
                    categoryID: .forum(13), title: "Discussions", path: "/hfr/Discussions/liste_sujet-1.htm",
                    subforums: [ForumLink(title: "Actualité", path: "/hfr/Discussions/Actualite/liste_sujet-1.htm")]
                )
            ])
        }
        let forums = ForumListModel(dataSource: data)
        return RootModel(
            forums: forums, categories: NavigationModel(dataSource: data, forums: forums),
            favorites: NavigationModel(dataSource: data, forums: forums, startupSource: .favorites),
            messages: MessageListModel(source: FakePrivateMessages()), store: store, initial: initial
        )
    }

    @Test func theNamesAreLegacys() {
        #expect(SettingKey.splitColumnVisibility.key == "HFRswiftIPadSplitColumnVisibilityV3")
        for columns in [SplitColumns.automatic, .all, .doubleColumn, .detailOnly] {
            #expect(SplitColumns(stored: columns.rawValue) == columns)
        }
        for columns in [SplitColumns.all, .doubleColumn, .detailOnly] { #expect(SplitColumns(columns.visibility) == columns) }
        // SwiftUI resolves `.automatic` for the device: on an iPhone it equals `.detailOnly`, which legacy then saves (`:1552-1562`).
        let automatic = SplitColumns.automatic.visibility
        #expect(SplitColumns(automatic) == (automatic == .detailOnly ? .detailOnly : .automatic))
        #expect(SplitColumns.detailOnly.rawValue == "detailOnly" && SplitColumns.doubleColumn.rawValue == "doubleColumn")
        #expect(SplitColumns(stored: "unknown") == .automatic)
    }

    @Test func twoColumnsAtFirstThenWhatWasShown() {
        let store = InMemorySettingsStore()
        let first = root(store)
        #expect(first.splitColumns == .doubleColumn)
        first.splitColumns = .all
        #expect(store.value(for: SettingKey.splitColumnVisibility) == "all")
        #expect(root(store).splitColumns == .all)
    }

    @Test func anotherListShowsTwoColumns() {
        let favorites = DuoSplitColumns.Layout(detailOnlyTopic: false, topic: "t", destination: .tab(.favorites))
        let messages = DuoSplitColumns.Layout(detailOnlyTopic: false, topic: nil, destination: .tab(.messages))
        for current in [NavigationSplitViewVisibility.all, .detailOnly, .automatic] {
            #expect(DuoSplitColumns.visibility(current, from: messages, to: favorites) == .doubleColumn, "\(current)")
        }
        // Réglages has its own columns: what the lists showed is kept.
        let settings = DuoSplitColumns.Layout(detailOnlyTopic: false, topic: nil, destination: .plus(.settings))
        #expect(DuoSplitColumns.visibility(.detailOnly, from: favorites, to: settings) == .detailOnly)
        // The same list with another topic keeps the user's choice.
        var other = favorites
        other.topic = "u"
        #expect(DuoSplitColumns.visibility(.all, from: favorites, to: other) == .all)
        #expect(DuoSplitColumns.visibility(.detailOnly, from: favorites, to: other) == .detailOnly)
    }

    @Test func aCategoryOpenedOrLeftShowsTwoColumnsAndASubforumDoesNot() async throws {
        let model = root(InMemorySettingsStore())
        await model.forums.loadIfNeeded()
        func layout() -> DuoSplitColumns.Layout { DuoSplitColumns.Layout(model: model, detailOnlyTopic: false) }
        let section = try #require(model.forums.loader.value?.sections.first)
        let list = layout()
        model.categories.selectedSource = section.source
        let category = layout()
        #expect(DuoSplitColumns.visibility(.all, from: list, to: category) == .doubleColumn)
        model.categories.selectedSource = try #require(section.rows.last).source
        #expect(DuoSplitColumns.visibility(.all, from: category, to: layout()) == .all)
        model.categories.selectedSource = nil
        #expect(DuoSplitColumns.visibility(.all, from: category, to: layout()) == .doubleColumn)
    }

    @Test func anOpenedNotificationShowsTheListAgain() async {
        let model = root(InMemorySettingsStore(), initial: .tab(.messages))
        let before = DuoSplitColumns.Layout(model: model, detailOnlyTopic: false)
        await model.open(.list)
        let after = DuoSplitColumns.Layout(model: model, detailOnlyTopic: false)
        #expect(DuoSplitColumns.visibility(.all, from: before, to: after) == .doubleColumn)
    }

    /// « Masquer la liste » is saved; with no topic at the next launch the list is back (`ensureVisibleIPadListIfNeeded`, `:2281-2290`).
    @Test func aHiddenListComesBackAtLaunchWithNoTopic() {
        let store = InMemorySettingsStore()
        root(store).splitColumns = .detailOnly
        let next = root(store).splitColumns.visibility
        let shown = DuoSplitColumns.visibility(next, detailOnlyTopic: false, wasDetailOnlyTopic: false, hasTopic: false)
        #expect(shown == .doubleColumn)
        #expect(DuoSplitColumns.listEnsured(next, hasTopic: false, destination: .tab(.favorites), listIsOverlay: true) == .doubleColumn)
    }

    // MARK: The empty detail column (`:2048-2091`)

    @Test func theEmptyDetailSaysLegacysSentences() {
        let all: [DetailPlaceholder] = [.categories(hasCategory: false), .categories(hasCategory: true), .favorites, .messages]
        #expect(all.allSatisfy { $0.title == "Aucun topic sélectionné" && $0.symbol == "text.bubble" })
        #expect(all.map(\.description) == [
            "Choisissez une catégorie dans la liste.", "Choisissez un topic dans la liste.", "Choisissez un favori dans la liste.",
            "Choisissez une conversation dans la liste."
        ])
    }
}
