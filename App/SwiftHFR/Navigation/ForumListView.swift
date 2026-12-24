import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (CategoriesListView, forumRowLabel, `:129-262`) @ 87fe0d1c. Differences: explicit inset-grouped
// style like the MP list (#427, #572) instead of the default list; the sub-forums are chosen from the topic list's menu, as in legacy
// (GAP-020, 021, 022); "1 sous-forum" in the singular. #1107: the list look (`listLook`) of every list. #1309: « Actualiser » is legacy's
// toolbar button (`:206-218` @ 87fe0d1c, `ToolbarRefreshButton`), at the bottom of the toolbar column on the iPhone Duo cover screen
// as legacy (`refreshToolbarPlacement`, GAP-713). Legacy's Catégories has no pull (#1904): the list
// has none. Failure and empty are legacy's rows of the list (`MainWindow.swift:160-169` @ 87fe0d1c, `ListStateRow`), no full-screen state.
/// The Catégories list: one flat row per forum with its icon and sub-forum count (flags and favourites have their own tab, LOT-170).
struct ForumListView: View {
    @Bindable var navigation: NavigationModel
    @State private var titleVisibility = TitleVisibility()
    @Environment(\.rowSelectionIsTransient) private var selectionIsTransient
    @Environment(\.phoneDisplayKind) private var phoneDisplayKind

    var body: some View {
        let loader = navigation.forums.loader
        List(selection: $navigation.selectedSource) {
            // #1107: every row of the list takes its look, once for the whole content.
            Group {
                ScreenLargeTitle(title: "Catégories", visibility: titleVisibility)
                ForEach(navigation.forums.stateRows) { ListStateRowView(row: $0) }
                if navigation.forums.showsRows, let content = loader.value {
                    ForEach(content.sections) { section in
                        row(section).densityRowMargin()
                            .listLookRow(isSelected: navigation.selectedSource == section.source, role: .category)
                            .tag(section.source)
                    }
                }
            }
            .listLookRows()
        }
        .listLook(legacyPalette: true) // explicit: the automatic style is a plain list in an iPad column (#1073)
        .listScreenHead(title: "Catégories", style: .largeThenInline, visibility: titleVisibility)
        // Loaded as the two other lists are: not while the window is away, a load in flight stopped and asked again on return (#1404).
        .sceneAwareListLoad(navigation.forums, id: 0)
        // Legacy's « Actualiser » (`MainWindow.swift:206-218` @ 87fe0d1c): the icon spins while loading, a tap reloads; after a
        // failure it is the way to try again.
        .toolbar {
            ToolbarItem(placement: phoneDisplayKind.refreshToolbarPlacement) {
                ToolbarRefreshButton(
                    isLoading: navigation.forums.isRefreshing, usesPrimaryStyle: navigation.forums.refreshUsesPrimaryStyle
                ) {
                    Task { await navigation.forums.refreshFromToolbar() }
                }
            }
        }
    }

    private func row(_ section: ForumSection) -> some View {
        HStack(spacing: 12) {
            ForumCategoryIconView(assetName: section.iconName)
            VStack(alignment: .leading, spacing: 4) {
                Text(section.title)
                if section.subforumCount > 0 {
                    Text(FrenchPlural.count(section.subforumCount, "sous-forum", "sous-forums"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            // Legacy's iPhone row is a `NavigationLink`, so the system's grey chevron; its iPad sidebar row is a plain `Button`
            // with none (`MainWindow.swift:170-189` @ 87fe0d1c, #825). The row is selected here, not a link: drawn only where the tab's
            // split collapsed to a stack (`rowSelectionIsTransient`, decided once by the host, never a size class read here).
            if selectionIsTransient { MenuRowChevron() }
        }
        .contentShape(Rectangle())
    }
}
