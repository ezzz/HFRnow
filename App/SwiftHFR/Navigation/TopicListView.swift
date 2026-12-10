import HFRModels
import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (ForumTopicsListView, ForumTopicsPaginationBar) @ 87fe0d1c and HFRswift/Swift/Favorites.swift
// (FavoritesListView) @ 2440d79; the section title opens its category (`Favorites.swift:344-372` @ 87fe0d1c). Differences: « page x / y »
// (« y+ » while HFR's pager gives a lower bound, no « last » then; GAP-024, #980); the sub-forum menu and the filter are `ForumScopeBar`
// (GAP-022, 023). LOT-185: the pager is the system bottom bar (`PagerToolbar`), the store-problem strip a `safeAreaBar`; GAP row pending
// #545. #770: "+" is hidden, not greyed, when the account cannot post (legacy `.disabled`, `MainWindow.swift:842` @ 87fe0d1c); the pull
// plays a light impact when it fires (#1207; legacy's played on completion, `refreshCompleted`, `:99-100`, pull `:791-792`).
// #1206: no refresh button in the top bar (legacy `:835-846`), the pull refreshes.
// List look (#803): one rounded block per section, flat rows, highlights as pills (`RowTint`), as legacy (`Favorites.swift:429, 738`,
// `MainWindow.swift:738-740`, `Common.swift:3677-3684` @ 87fe0d1c). Differences: Favoris and Drapeaux (legacy's one
// Favoris view, `vos_sujets` 0 or 1) pill only super favourites, as legacy; the category lists pill every flagged row, as legacy's
// `MainWindow` (GAP-027, GAP-227). #1073: the inset-grouped style is explicit, as Catégories and Messages. Legacy sets no style
// (`Favorites.swift:666`, `MainWindow.swift:663` @ 87fe0d1c) and paints its palette behind the list (`.scrollContentBackground(.hidden)`,
// `Favorites.swift:744-745`, `MainWindow.swift:789-790`); its iPad look is not measured (87fe0d1c does not build). Here the automatic
// style was a plain list in an iPad column (measured), unlike Catégories and Messages; the iPad choice waits on #648 (GAP-1073).
// #1107: that style is the classic look of `listLook`; « Lignes denses » draws the rows without the card (`DenseListLook`).
/// The middle column: the topics of the selected source, with pagination for forums.
struct TopicListView: View {
    let model: TopicListModel
    @Binding var selection: TopicSummary?
    /// The post filter, offered on a favourite's context menu (LOT-114); nil hides the entry.
    var filtering: FilteredPostsModel?
    /// The current account's composer (LOT-089); nil when logged out, which hides "Nouveau sujet".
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
    @Environment(ExperimentalSettings.self) private var experimental: ExperimentalSettings?
    @Environment(\.phoneDisplayKind) private var phoneDisplayKind
    @Environment(\.listDensity) private var density
    @State private var titleVisibility = TitleVisibility()
    @State private var newTopic: ReplyComposerModel?
    /// The row whose page prompt is shown.
    @State private var pagePrompt: TopicSummary?
    /// What the rows' menus do that this list owns (#1510).
    @State private var rowActions = TopicListRowActions()
    /// The time the rows' relative dates are told against, besides the load's own (`RelativeDateClock`, #1510).
    @State private var labelsNow = Date.distantPast

    var body: some View {
        let loader = counting(.body, model.loader, title: titleVisibility)
        // Read here, in the list's body, not in the rows' lazy builders (#1510): the rows' builds read no model property, so a
        // model change reaches them through their values only.
        let groups = loader.value == nil ? [] : model.displayedGroups
        let states = model.rowStates(of: groups, selection: selection, now: max(loader.loadedAt, labelsNow))
        let actions = updatedRowActions()
        List(selection: $selection) {
            // #1107: every row of the list takes its look, once for the whole content.
            Group {
                if titleStyle == .largeThenInline {
                    ScreenLargeTitle(title: model.source.navigationTitle, visibility: titleVisibility)
                }
                if let scope { ForumScopeBar(model: model, scope: scope) }
                if loader.value != nil {
                    ForEach(groups) { group in
                        if !group.foldedSections.isEmpty, let favorites = model.favorites {
                            FoldedCategoriesSection(group: group, options: favorites)
                        } else if let title = group.title {
                            Section {
                                if !group.isCollapsed { rows(group.topics, states: states, actions: actions) }
                            } header: {
                                header(group, title: title).themedBandHeader()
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
        .onChange(of: selection) { _, opened in if let opened { model.markOpened(opened) } }
        .listLook() // explicit: the automatic style is a plain list in an iPad column (#1073)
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
        .listScreenFooter(
            loader: loader, confirmation: model.sentConfirmation, closeConfirmation: model.clearSentConfirmation, retry: model.retry
        )
        .pagerBar(Self.isPagerShown(for: loader.value, source: model.source) ? model.pager : nil)
        .toolbar {
            if showsAccountMenu { ToolbarItem(placement: AccountMenuButton.placement(on: phoneDisplayKind)) { AccountMenuButton() } }
            // Trailing group: "+" only. Legacy adds a refresh button after it (`MainWindow.swift:835-846` @ 87fe0d1c); here the list
            // refreshes on a pull (`.pullToRefresh`, #1207), as the operator asked (#1206), on the Duo cover screen too (GAP-713).
            ToolbarItemGroup(placement: .topBarTrailing) {
                // Legacy's « show all categories » button (#1834, `Favorites.swift:808-846` @ 87fe0d1c), only on the Favoris lists.
                // The « Non lus / Tous » filter (#1058) is a toggle of the « Options » menu.
                if let favorites = model.favorites { FavoritesAllCategoriesButton(options: favorites) }
                if let composer, let target = model.newTopicTarget {
                    Button { newTopic = ReplyComposerModel(composing: .newTopic(target), services: composer) } label: {
                        Label("Nouveau sujet", systemImage: "plus")
                    }
                }
            }
        }
        // EXPERIMENTAL(modernComposer, #904): replaces the composer sheet's modality over a pushed list, its back and its toolbar
        // (#1568); outside the toolbar, so its items are disabled too.
        .dockedComposerShieldsPushedScreen()
        .sheet(item: $newTopic) { composer in
            ReplyComposerView(model: composer) { reason in
                Task { await model.newTopicDidClose(reason) }
            }
        }
        .pullToRefresh(isRefreshing: model.loader.isLoading) { await model.loader.didUpdate { await model.refresh() } }
        .sceneAwareListLoad(model, id: model.wantedFilter)
        .relativeDateClock($labelsNow, clock: model.loader.clock)
        .modifier(RowActionFailureAlert(model: model))
        .modifier(TopicPagePrompt(topic: $pagePrompt) { topic, opening in
            model.markOpened(topic) // the prompt can open the topic already selected, which changes no selection (#1711)
            open?(topic, opening)
        })
    }

    /// « page x / y » with its menu and the ‹ › pills show on a paged list of more than one page (legacy `shouldShowPagination`,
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

    /// The tint of a row: the super favourite's orange or the flag's colour, nil when nothing is highlighted. The selected row keeps
    /// its pill over the selection tint (#1073).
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
                // The row background outside the equatable row, beside the tag: set inside it, the dense look's selection
                // highlight was lost on a later layout pass (#1572, `denseLookKeepsTheSelectedTopicHighlighted`).
                .listLookRow(isSelected: state.isSelected, isAlternate: state.isAlternate)
                // Also outside the equatable row: set inside it, the insets never reached the list (#1677).
                .densityRowInsets()
                .reselectOnTap(topic, in: $selection) // A re-tap of the open topic closes the Duo's list column (#1852).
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

    /// EXPERIMENTAL(denseRows, #905 F): bold section titles in the dense view; nil keeps the default weight.
    private var titleWeight: Font.Weight? { DenseRowFormat.titleWeight(experimental) }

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
                Button { openCategory(source) } label: { Text(title).foregroundStyle(.primary).sectionTitleWeight(titleWeight) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(speech.label)
                    .accessibilityHint(speech.hint)
                    .accessibilityAddTraits(.isButton)
            } else {
                Text(title).sectionTitleWeight(titleWeight)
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
        }
        .densityHeaderMargin())
    }
}

extension TopicListView {
    @ViewBuilder
    private func overlay(_ loader: ContentLoader<TopicListContent>) -> some View {
        if let content = loader.value {
            if content.isEmpty, let reason = content.emptyReason {
                EmptyReasonView(reason: reason, texts: .topics, prompt: model.signInPrompt(current:), refresh: model.refresh)
            } else if model.showsNoUnreadFavorites, let favorites = model.favorites {
                // Nothing unread only when no row is: an unread row inside a folded section is hidden, not absent.
                NoUnreadTopicsView(options: favorites)
            } else if model.allSectionsHidden, let favorites = model.favorites {
                AllSectionsCollapsedView(options: favorites)
            }
        } else {
            ScreenStateView(state: ScreenLoadState(error: loader.error, isLoading: loader.isLoading), retry: model.retry)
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
