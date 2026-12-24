import HFRModels
import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (ForumTopicsListView, ForumTopicsPaginationBar) @ 87fe0d1c and HFRswift/Swift/Favorites.swift
// (FavoritesListView) @ 2440d79; the section title opens its category (`Favorites.swift:344-372` @ 87fe0d1c). Differences: « page x / y »
// (« y+ » while HFR's pager gives a lower bound, no « last » then; GAP-024, #980); the sub-forum menu and the filter are `ForumScopeBar`
// (GAP-022, 023). LOT-185: the pager is legacy's glass row (`PagerToolbar`, #1953), the store-problem strip a `safeAreaBar`;
// GAP row pending #545. "+" is greyed when the account cannot post (`.disabled`, `MainWindow.swift:842` @ 87fe0d1c, #2036); the pull
// is the system's `.refreshable`, top only, with legacy's completion haptic (`refreshCompleted`, `:99-100`, pull `:791-792`; #1904).
// #1309: « Actualiser » is legacy's toolbar button (`:835-852`, Favoris `MainToolbar.swift:46-58` @ 87fe0d1c), beside the pull.
// List look (#803): one rounded block per section, flat rows, highlights as pills (`RowTint`), as legacy (`Favorites.swift:429, 738`,
// `MainWindow.swift:738-740`, `Common.swift:3677-3684` @ 87fe0d1c). Differences: Favoris and Drapeaux (legacy's one
// Favoris view, `vos_sujets` 0 or 1) pill only super favourites, as legacy; the category lists pill every flagged row, as legacy's
// `MainWindow` (GAP-027, GAP-227). #1073: the inset-grouped style is explicit, as Catégories and Messages. Legacy sets no style
// (`Favorites.swift:666`, `MainWindow.swift:663` @ 87fe0d1c) and paints its palette behind the list (`.scrollContentBackground(.hidden)`,
// `Favorites.swift:744-745`, `MainWindow.swift:789-790`); its iPad look is not measured (87fe0d1c does not build). Here the automatic
// style was a plain list in an iPad column (measured), unlike Catégories and Messages; the iPad choice waits on #648 (GAP-1073).
// #1107: that style is the look of `listLook`.
/// The middle column: the topics of the selected source, with pagination for forums.
struct TopicListView: View {
    let model: TopicListModel
    @Binding var selection: TopicSummary?
    /// The post filter, offered on a favourite's context menu (LOT-114); nil hides the entry.
    var filtering: FilteredPostsModel?
    /// The current account's composer (LOT-089); nil when logged out, which greys "Nouveau sujet".
    var composer: ComposerServices?
    /// Opens a row's topic at a page its menu names (LOT-125); nil hides those entries.
    var open: ((TopicSummary, TopicOpening) -> Void)?
    /// The sub-forum menu and the Tous / Favoris / Suivis / Lus filter of a forum list; nil on flags and favourites.
    var scope: ForumScope?
    /// Favoris: opens the category a section title names (legacy `headerTitleView`, `Favorites.swift:344-372` @ 87fe0d1c).
    var openCategory: ((TopicSource) -> Void)?
    /// How the title shows: a large title that becomes the plain bar title on Favoris, the plain bar title with its page line on the
    /// lists a forum row pushes (#977, #978, #1693).
    var titleStyle: ScreenTitleStyle = .inline
    /// The account button after the back button of a pushed list (`MainWindow.swift:803-818` @ 87fe0d1c, #425); off on the Favoris root.
    var showsAccountMenu = false
    @Environment(\.phoneDisplayKind) private var phoneDisplayKind
    @Environment(\.favoritesDensity) private var favoritesDensity
    @Environment(\.rowSelectionIsTransient) private var selectionIsTransient
    @Environment(AccountsModel.self) private var accounts: AccountsModel?
    @State private var titleVisibility = TitleVisibility()
    @State private var newTopic: ReplyComposerModel?
    /// The row whose page prompt is shown.
    @State private var pagePrompt: TopicSummary?
    /// What the rows' menus do that this list owns (#1510).
    @State private var rowActions = TopicListRowActions()
    /// The time the rows' relative dates are told against, besides the load's own (`RelativeDateClock`, #1510).
    @State private var labelsNow = Date.distantPast

    /// « Mode compact » tightens the Favoris lists alone (`Favorites.swift:484-486` @ 87fe0d1c; `MainWindow.swift:771` is fixed, #2053).
    private var density: ListDensity { Self.density(for: model.source, favorites: favoritesDensity) }

    /// The density of the list of `source`, `favorites` being the one « Mode compact » asks for.
    static func density(for source: TopicSource, favorites: ListDensity) -> ListDensity {
        source.isFavoritesList ? favorites : .regular
    }

    /// The owner's selection, less the « none » the list may write when the open topic's row leaves it (`keepsSelection`, #2053).
    private var rowSelection: Binding<TopicSummary?> {
        Binding(
            get: { selection },
            set: { written in
                if !model.keepsSelection(selection, over: written, inStack: selectionIsTransient) { selection = written }
            }
        )
    }

    var body: some View {
        let loader = counting(.body, model.loader, title: titleVisibility)
        // Read here, in the list's body, not in the rows' lazy builders (#1510): the rows' builds read no model property, so a
        // model change reaches them through their values only.
        let groups = model.showsRows ? model.displayedGroups : []
        let states = model.rowStates(of: groups, selection: selection, now: max(loader.loadedAt, labelsNow))
        let actions = updatedRowActions()
        List(selection: rowSelection) {
            // #1107: every row of the list takes its look, once for the whole content.
            Group {
                if titleStyle == .largeThenInline {
                    ScreenLargeTitle(title: model.source.navigationTitle, visibility: titleVisibility)
                }
                if let scope { ForumScopeBar(model: model, scope: scope) }
                ForEach(model.stateRows(accounts: accounts)) { ListStateRowView(row: $0) }
                if model.showsRows {
                    ForEach(groups) { group in
                        if let title = group.title {
                            Section {
                                if !group.isCollapsed { rows(group.topics, states: states, actions: actions) }
                            } header: {
                                header(group, title: title)
                            }
                        } else {
                            rows(group.topics, states: states, actions: actions)
                        }
                    }
                }
            }
            .listLookRows()
        }
        // #1711: a row opened (selected) reads as visited, in the stack, the iPad split and the Duo inner screen alike.
        .onChange(of: selection) { _, opened in
            // Not for its filtered posts: they are read without the account, so HFR still has the topic unread (#2031).
            if let opened, !(filtering?.isShowing(opened.id) ?? false) { model.markOpened(opened) }
        }
        .listLook(legacyPalette: true) // explicit: the automatic style is a plain list in an iPad column (#1073)
        .listSectionSpacing(density.topicSectionSpacing) // legacy `sectionSpacing` (#1677)
        .listScreenHead(
            title: model.source.navigationTitle, style: titleStyle,
            subtitle: Self.pageLine(for: loader.value, source: model.source, style: titleStyle), visibility: titleVisibility
        ) { overlay(loader) }
        .safeAreaBar(edge: .top) {
            if let favorites = model.favorites, let problem = favorites.storeProblem {
                VStack(alignment: .leading, spacing: 4) {
                    Label(problem, systemImage: "exclamationmark.triangle")
                    if favorites.canDiscardUnreadable {
                        UnreadableDataRecoveryButton(content: "les sections repliées et les super-favoris") {
                            await favorites.discardUnreadable()
                        }
                    }
                }
                .font(.footnote)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .listScreenFooter()
        .pagerBar(Self.isPagerShown(for: model.showsRows ? loader.value : nil, source: model.source) ? model.pager : nil)
        .toolbar {
            if showsAccountMenu { ToolbarItem(placement: AccountMenuButton.placement(on: phoneDisplayKind)) { AccountMenuButton() } }
            // Trailing group: "+" then « Actualiser » (`MainWindow.swift:835-846`, Favoris `MainToolbar.swift:46-58` @ 87fe0d1c, #1309),
            // beside the pull (`.refreshable`). On the Duo cover screen it is its own bottom-bar item (`:844-852`, GAP-713).
            ToolbarItemGroup(placement: .topBarTrailing) {
                // Legacy's « show all categories » button and its long-press menu (#1834, `Favorites.swift:808-846` @ 87fe0d1c), only
                // on the Favoris lists.
                if let favorites = model.favorites {
                    FavoritesAllCategoriesButton(options: favorites, page: model.displayedFavoritesPage)
                }
                if model.source.isForumList {
                    let target = model.newTopicTarget
                    Button("Nouveau sujet", systemImage: "plus") {
                        guard let composer, let target else { return }
                        newTopic = ReplyComposerModel(composing: .newTopic(target), services: composer)
                    }
                    .disabled(composer == nil || target == nil) // `MainWindow.swift:842` @ 87fe0d1c
                }
                if !phoneDisplayKind.placesThumbActionsAtBottom { refreshButton }
            }
            if phoneDisplayKind.placesThumbActionsAtBottom {
                ToolbarItem(placement: phoneDisplayKind.refreshToolbarPlacement) { refreshButton }
            }
        }
        // « Retour » on the cover screen, on a category's pushed list (`MainWindow.swift:854` @ 87fe0d1c); the Favoris root is no push.
        .coverScreenBottomBackButton(on: .topicList)
        .sheet(item: $newTopic) { composer in
            ReplyComposerView(model: composer) { reason in
                Task { await model.newTopicDidClose(reason) }
            }
        }
        // Legacy's system pull, top only (`MainWindow.swift:791`, `Favorites.swift:747` @ 87fe0d1c), with its completion haptic
        // (`MainWindow.swift:40, 100`, `Favorites.swift:276`).
        .refreshable { await UserRefresh.run(model.loader, startsWithHaptic: false) { await model.refresh() } }
        .sceneAwareListLoad(model, id: model.wantedFilter)
        .relativeDateClock($labelsNow, clock: model.loader.clock)
        .environment(\.listDensity, density) // read by the rows: their insets and pill
        .modifier(RowActionFailureAlert(model: model))
        .modifier(TopicPagePrompt(topic: $pagePrompt) { topic, opening in
            model.markOpened(topic) // the prompt can open the topic already selected, which changes no selection (#1711)
            open?(topic, opening)
        })
    }

    private var refreshButton: some View {
        ToolbarRefreshButton(isLoading: model.isRefreshing, usesPrimaryStyle: model.refreshUsesPrimaryStyle) {
            Task { await model.refreshFromToolbar() }
        }
    }

    /// The pager (legacy's glass row) shows on a paged list of more than one page (legacy `shouldShowPagination`,
    /// `MainWindow.swift:407-409` @ 87fe0d1c); the pager itself is `PagedList.pager` (#980, #1543).
    static func isPagerShown(for content: TopicListContent?, source: TopicSource) -> Bool {
        source.isPaged && content.map { $0.page > 1 || $0.hasNext } == true
    }

    /// The line under the title of a pushed category list: « Page x / y » as legacy (`navigationSubtitleText`, `MainWindow.swift:412-418`
    /// @ 87fe0d1c), on the lists the pager is shown on. A main screen (Favoris) has none: its large title stands alone.
    static func pageLine(for content: TopicListContent?, source: TopicSource, style: ScreenTitleStyle) -> String? {
        guard style == .inline, isPagerShown(for: content, source: source), let content else { return nil }
        return PageLine.text(page: content.page, count: content.pageCount, isExact: content.pageCountIsExact)
    }

    /// Whether a flagged row is a pill: not in Favoris and Drapeaux, legacy's one Favoris view (`Favorites.swift:1134` @ 87fe0d1c).
    static func flagPills(for source: TopicSource) -> Bool { !source.isFavoritesList }

    /// The tint of a row: the super favourite's orange or the flag's colour, nil when nothing is highlighted. The open topic's row
    /// draws legacy's solid rectangle instead (`RowPill`).
    /// `flagPills` false (Favoris) leaves only the super favourite a pill: legacy tints no other row there (`Favorites.swift:1134`
    /// @ 87fe0d1c); the default row shows no flag colour there.
    static func rowTint(
        topic: TopicSummary, showsFlag: Bool = true, isSuperFavorite: Bool, flagPills: Bool = true
    ) -> RowTint? {
        let flag = showsFlag && flagPills ? topic.flag : nil
        guard let accent = TopicRowCues.accent(flag: flag, isSuperFavorite: isSuperFavorite) else {
            return nil
        }
        return RowTint(tint: accent.color, weight: accent.weight)
    }

    /// The rows of a group (#1510): each a `TopicListRow` of values, equal while what it shows is the same.
    private func rows(
        _ topics: [TopicSummary], states: [TopicSummary.ID: TopicListRowState], actions: TopicListRowActions
    ) -> some View {
        ForEach(topics) { topic in
            let state = states[topic.id] ?? TopicListRowState()
            TopicListRow(topic: topic, state: state, model: model, filtering: filtering, actions: actions)
                .equatable()
                // The row background outside the equatable row, beside the tag: set inside it, the selection highlight was
                // lost on a later layout pass (#1572).
                .listLookRow(isSelected: state.isSelected)
                // Also outside the equatable row: set inside it, the insets never reached the list (#1677).
                .densityRowInsets()
                // A re-tap of the open topic closes the Duo's list column (#1852) and leaves its filtered posts (#2031).
                .reselectOnTap(topic, in: $selection) { filtering?.onRowTap(topic) }
                .tag(topic)
        }
    }

    /// Hands the rows' menus what this build of the list does (the owner's `open`, this list's page prompt). Not observed: the
    /// menus read it when they open.
    private func updatedRowActions() -> TopicListRowActions {
        // A topic opened from a row's menu reads as visited too (#1711); the row itself is marked by the selection (the `.onChange` above).
        rowActions.open = open.map { open in { [model] topic, opening in model.markOpened(topic); open(topic, opening) } }
        rowActions.askPage = { [pagePrompt = $pagePrompt] in pagePrompt.wrappedValue = $0 }
        return rowActions
    }

    /// The fold chevron's hit area: legacy's 38 × 28 (`Favorites.swift:1088` @ 87fe0d1c). It is an overlay, so it adds nothing to the
    /// header's height (a 44 pt frame in the row made the header 64 pt high against legacy's 36, #1677).
    static let chevronHitSize = CGSize(width: 38, height: 28)
    /// The room the header leaves at its end for the chevron (legacy `.padding(.trailing, 34)`).
    static let headerTrailingRoom: CGFloat = 34

    /// A category header with its topic count and, when the section has topics, the fold chevron (legacy `sectionHeader`).
    private func header(_ group: TopicGroup, title: String) -> some View {
        let padding = density.headerPadding(isCollapsed: group.isCollapsed)
        return counting(.header(group.id), HStack(spacing: 10) {
            if let source = group.opens, let openCategory {
                let speech = TopicRowCues.sectionTitleSpeech(title)
                Button { openCategory(source) } label: { Text(title).foregroundStyle(.primary) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(speech.label)
                    .accessibilityHint(speech.hint)
                    .accessibilityAddTraits(.isButton)
            } else {
                Text(title)
            }
            Spacer(minLength: 8)
            Text("\(group.topics.count)").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                .accessibilityLabel(TopicRowCues.topicCountLabel(group.topics.count))
        }
        .padding(.top, padding.top)
        .padding(.bottom, padding.bottom)
        .padding(.trailing, model.favorites == nil ? 0 : Self.headerTrailingRoom)
        .overlay(alignment: .trailing) {
            if group.isCollapsible, let favorites = model.favorites {
                Button {
                    Task { await favorites.toggleCollapsed(group.id) }
                } label: {
                    SectionFoldChevron(isCollapsed: group.isCollapsed)
                        .foregroundStyle(.secondary)
                        .frame(width: Self.chevronHitSize.width, height: Self.chevronHitSize.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(group.isCollapsed ? "Déplier \(title)" : "Plier \(title)")
            }
        })
    }
}

extension TopicListView {
    @ViewBuilder
    private func overlay(_ loader: ContentLoader<TopicListContent>) -> some View {
        if let prompt = model.signInPrompt(accounts: accounts) {
            // Logged out Favoris: legacy's prompt at once, not a row, whatever the load does (`Favorites.swift:666-681` @ 87fe0d1c).
            SignInPromptView(prompt: prompt, refresh: model.refresh)
        } else if model.showsRows {
            if model.allSectionsHidden, let favorites = model.favorites {
                AllSectionsCollapsedView(options: favorites)
            }
        }
    }
}

/// `arrow.clockwise` that spins while loading (legacy `ToolbarRefreshIcon`, `Common.swift:393-404` @ 87fe0d1c). The button's label is
/// never swapped for a `ProgressView`: legacy found that makes the Liquid Glass toolbar morph balloon on the Duo inner display.
struct ToolbarRefreshIcon: View {
    let isLoading: Bool

    var body: some View {
        Image(systemName: "arrow.clockwise")
            .symbolEffect(.rotate, options: .repeating, isActive: isLoading)
    }
}
