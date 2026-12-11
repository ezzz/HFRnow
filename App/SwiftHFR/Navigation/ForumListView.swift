import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (CategoriesListView, forumRowLabel, `:129-262`) @ 87fe0d1c. Differences: explicit inset-grouped
// style like the MP list (#427, #572) instead of the default list; the sub-forums are chosen from the topic list's menu, as in
// legacy (GAP-020, 021, 022); "1 sous-forum" in the singular. #1107: the list look (`listLook`) of every list; the dense look keeps
// the icons with less height and a wider icon gap (`DenseListLook`). GAP-713: no « Actualiser » button, on the iPhone Duo cover
// screen either (legacy puts one at the bottom of the toolbar column there, `:206` @ 87fe0d1c, drawn at the top, a defect): a pull
// refreshes the list everywhere (operator, #1239, following #1206).
/// The Catégories list: one flat row per forum with its icon and sub-forum count (flags and favourites have their own tab, LOT-170).
struct ForumListView: View {
    @Bindable var navigation: NavigationModel
    @State private var titleVisibility = TitleVisibility()
    @Environment(\.rowSelectionIsTransient) private var selectionIsTransient
    @Environment(ExperimentalSettings.self) private var experimental: ExperimentalSettings?

    var body: some View {
        let loader = navigation.forums.loader
        let look = ListLook.current(experimental)
        List(selection: $navigation.selectedSource) {
            // #1107: every row of the list takes its look, once for the whole content.
            Group {
                ScreenLargeTitle(title: "Catégories", visibility: titleVisibility)
                if let content = loader.value {
                    // Noël soft piles a little snow on the card's top edge, in the section header above it (LOT-166).
                    SeasonalSnowCapSection {
                        ForEach(content.sections) { section in
                            row(section, look: look).themedRowText().densityRowMargin().denseCategoryRowInsets(look)
                                .listLookRow(isSelected: navigation.selectedSource == section.source)
                                .tag(section.source)
                        }
                    }
                }
            }
            .listLookRows()
        }
        .listLook(legacyPalette: true) // explicit: the automatic style is a plain list in an iPad column (#1073)
        .listScreenHead(title: "Catégories", style: .largeThenInline, visibility: titleVisibility) { overlay(loader) }
        .listScreenFooter(loader: loader, retry: navigation.forums.reload)
        .pullToRefresh(isRefreshing: loader.isLoading) { await navigation.forums.reloadSucceeded() }
        // Loaded as the two other lists are: not while the window is away, a load in flight stopped and asked again on return (#1404).
        .sceneAwareListLoad(navigation.forums, id: 0)
    }

    @ViewBuilder
    private func overlay(_ loader: ContentLoader<ForumListContent>) -> some View {
        if loader.value == nil {
            ScreenStateView(
                state: ScreenLoadState(error: loader.error, isLoading: loader.isLoading), loadingLabel: "Chargement des forums",
                retry: navigation.forums.reload
            )
        }
    }

    private func row(_ section: ForumSection, look: ListLook) -> some View {
        // EXPERIMENTAL(denseRows, #1107): the dense look replaces the classic spacings (12 and 4).
        HStack(spacing: look == .dense ? DenseListLook.categoryIconSpacing : 12) {
            ForumCategoryIconView(assetName: section.iconName)
            VStack(alignment: .leading, spacing: look == .dense ? DenseListLook.categoryLineSpacing : 4) {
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
