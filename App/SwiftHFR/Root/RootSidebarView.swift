import SwiftUI

// Port of HFRswift/Swift/MainWindow.swift (RootTabView.iPadSidebarRoot) @ 2440d79. Differences: sectioned sidebar taken from master, not
// 2440d79 (four plain tabs there; GAP-211, 218; UXD); the account button is on the list column, not on the sidebar, as legacy
// (`MainWindow.swift:1876-1904` has none, `:199-205`, `:803-818` have it @ 87fe0d1c, #1147; `SidebarAccountMenu`).
// Section titles, sidebar title and the three-column Bookmarks and Alertes Qualitay follow `iPadSidebarRoot` @ 87fe0d1c
// (`MainWindow.swift:1849-1901`, GAP-211, GAP-218, #685). The iPhone Duo's inner screen gets it too, its topic full width in
// portrait (`prefersDetailOnlyTopic`, `MainWindow.swift:1390-1396, 1755-1762, 2128-2135, 2215-2217, 2281-2290` @ 87fe0d1c,
// LOT-147, GAP-215). Rounded section cards (`listLook()`) where legacy keeps the system sidebar style (`MainWindow.swift:1878-1903`
// @ 87fe0d1c, no list style): operator decision of 2026-12-02, #1627, extending GAP-1107 to the sidebar.
/// The split root of a regular-width iPad and of the unfolded iPhone Duo: the legacy sidebar (lists, tools, Plus entries), with
/// the topic list and the reader beside it.
struct RootSidebarView: View {
    @Bindable var model: RootModel
    let environment: AppEnvironment
    /// The columns of the destinations that list topics: two at the first launch, then what was last shown (`RootModel.splitColumns`,
    /// `MainWindow.swift:1378, 1489-1562` @ 87fe0d1c, #2036).
    @State private var visibility: NavigationSplitViewVisibility
    /// The columns of the destinations without a list (Réglages…): all of them each time one opens, not saved
    /// (`iPadDirectSidebarVisibility`, `:1366, 2134` @ 87fe0d1c).
    @State private var directVisibility = NavigationSplitViewVisibility.all
    @State private var compactColumn = NavigationSplitViewColumn.sidebar
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// The Duo portrait rule (`DuoSplitColumns.prefersDetailOnlyTopic`), measured by `RootLayout`, which outlives a fold.
    private let detailOnlyTopic: Bool

    init(model: RootModel, environment: AppEnvironment, detailOnlyTopic: Bool = false) {
        self.model = model
        self.environment = environment
        self.detailOnlyTopic = detailOnlyTopic
        // An unfold builds this root with the topic already open: its first frame shows the topic alone in portrait, not three
        // columns first (legacy keeps `isPortraitLayout` in the root that survives the swap, `MainWindow.swift:1361`).
        _visibility = State(initialValue: DuoSplitColumns.visibility(
            model.splitColumns.visibility, detailOnlyTopic: detailOnlyTopic, wasDetailOnlyTopic: detailOnlyTopic,
            hasTopic: model.splitDetailTopic != nil
        ))
    }

    var body: some View {
        layout
            .filteredPosts(model.categories.filtering, reader: environment.reader, composer: environment.composer)
            .filteredPosts(model.favorites.filtering, reader: environment.reader, composer: environment.composer)
            // The system writes `.detailOnly` itself when the sidebar overlay of the Duo's portrait closes over a destination with no
            // topic: a placeholder alone, full width, with nothing to follow it up (#1872).
            .onChange(of: visibility) { _, _ in ensureVisibleList() }
            // Saved whoever wrote it: the system's column control, « Masquer la liste », a topic opened in the Duo's portrait.
            .onChange(of: visibility, initial: true) { _, shown in model.splitColumns = SplitColumns(shown) }
            // Legacy re-runs `ensureVisibleIPadListIfNeeded` on both size classes and on appear (`MainWindow.swift:1727, 1743, 2515`
            // @ 87fe0d1c).
            .onChange(of: horizontalSizeClass) { _, _ in ensureVisibleList(always: true) }
            .onChange(of: verticalSizeClass) { _, _ in ensureVisibleList(always: true) }
            .onAppear { ensureVisibleList(always: true) }
            .onChange(of: detailLayout) { old, new in
                if old.destination != new.destination, !DuoSplitColumns.usesList(new.destination) { directVisibility = .all }
                visibility = DuoSplitColumns.visibility(visibility, from: old, to: new)
            }
    }

    /// `always` false (a write of the columns, #1872): only where the list is an overlay, so a hide-all on an iPad stays.
    private func ensureVisibleList(always: Bool = false) {
        let next = DuoSplitColumns.listEnsured(
            visibility, hasTopic: detailLayout.hasTopic, destination: model.sidebarDestination, listIsOverlay: always || detailOnlyTopic
        )
        if next != visibility { visibility = next }
    }

    /// What « Masquer la liste » does (#1449); nil when the detail column does not offer it.
    private var hideListColumn: (@MainActor () -> Void)? {
        guard HideListColumn.isOffered(
            visibility: visibility, hasTopic: detailLayout.hasTopic, destination: model.sidebarDestination
        ) else { return nil }
        return { visibility = .detailOnly }
    }

    /// What the column visibility follows: the Duo portrait rule, the topic on screen and the destination.
    private var detailLayout: DuoSplitColumns.Layout { DuoSplitColumns.Layout(model: model, detailOnlyTopic: detailOnlyTopic) }

    /// The sidebar and the list take legacy's column widths (`MainWindow.swift:1859, 1903` @ 87fe0d1c): with the system's
    /// default widths (280 and 340) the three columns do not fit the Duo's landscape inner screen (951 pt), so the sidebar opens
    /// over the list; with these (at most 280, 300 to 480) UIKit tiles them, the sidebar beside the list (#1631, measured on an
    /// iPad simulator at 951 × 669, `SidebarColumnsHostedTests.swift`). Both splits are `.balanced`, as legacy (`:1863, 1873`): the
    /// style alone changes nothing here, but one style type for every size keeps a rotation from rebuilding the split and the
    /// topic being read (`:1392-1393`).
    @ViewBuilder
    private var layout: some View {
        if case .plus(let entry) = model.sidebarDestination, !entry.usesTopicList {
            // Legacy: these Plus entries have no list, so a two-column split with the entry in a stack in the detail column
            // (`MainWindow.swift:1326-1333`, `:1865-1872` @ 87fe0d1c).
            NavigationSplitView(columnVisibility: $directVisibility, preferredCompactColumn: $compactColumn) {
                SidebarList(model: model).appScreenBackground()
            } detail: {
                // A new identity per entry, so the stack drops what the previous entry had pushed.
                ThemedNavigationStack { PlusEntryView(entry: entry, model: model, environment: environment) }
                    .id(entry)
            }
            .navigationSplitViewStyle(.balanced)
        } else {
            NavigationSplitView(columnVisibility: $visibility) {
                SidebarList(model: model).appScreenBackground()
            } content: {
                content.appScreenBackground()
                    .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 480) // Legacy's list column (`MainWindow.swift:1859`).
            } detail: {
                detail.appScreenBackground()
                    .environment(\.hideListColumn, hideListColumn)
            }
            .navigationSplitViewStyle(.balanced)
        }
    }

    @ViewBuilder
    private var content: some View {
        let showsAccountMenu = SidebarAccountMenu.isOnListColumn(of: model.sidebarDestination)
        switch model.sidebarDestination {
        case .tab(.categories):
            CategoriesSidebarColumn(
                navigation: model.categories, composer: environment.composer, showsAccountMenu: showsAccountMenu
            )
        case .tab(.favorites):
            TopicsColumn(navigation: model.favorites, composer: environment.composer, openCategory: { model.showCategoryFromFavorites($0) })
                .accountMenuToolbarItem(isShown: showsAccountMenu)
        case .tab(.messages):
            MessagesListColumn(model: model.messages, composer: environment.composer, showsAccountMenu: showsAccountMenu)
        case .plus(let entry):
            // Bookmarks and Alertes Qualitay: the list in its own stack; a row opens its topic beside it through `openTopicInDetail`.
            PlusListColumn(entry: entry, opener: Self.detailOpener(model: model, environment: environment, entry: entry)) {
                PlusEntryView(entry: entry, model: model, environment: environment)
            }
        case .tab(.more):
            // Unreachable: `sidebarDestination` maps Plus to Réglages.
            EmptyView()
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch model.sidebarDestination {
        case .tab(.categories): ReaderColumn(navigation: model.categories, reader: environment.reader, composer: environment.composer)
        case .tab(.favorites): ReaderColumn(navigation: model.favorites, reader: environment.reader, composer: environment.composer)
        case .tab(.messages): MessageReaderColumn(model: model.messages, reader: environment.reader, composer: environment.composer)
        case .plus(let entry): PlusDetailColumn(entry: entry, model: model, environment: environment)
        case .tab(.more): EmptyView() // Unreachable, as in `content`.
        }
    }

    /// What a row of `entry`'s list calls to open a topic as the entry's reader (`RootModel.detailReaders`): a new reader over this
    /// session's pages. Beside the list in the split; on the Plus stack of the tab bar (`PlusStackReader`, `besideTheList` false).
    static func detailOpener(
        model: RootModel, environment: AppEnvironment, entry: PlusEntry, besideTheList: Bool = true
    ) -> OpenTopicInDetail {
        OpenTopicInDetail(
            open: { target, title in
                model.openInDetail(
                    TopicReaderModel(
                        target: target, title: title, source: environment.topicPages,
                        renderOptions: environment.reader.settings.renderOptions
                    ),
                    for: entry
                )
            },
            close: { model.closeDetail(for: entry) },
            besideTheList: besideTheList
        )
    }
}

/// The sidebar column's list: the sections of `SidebarDestination.sections` as the rounded cards of every list (#1627). Its own
/// view, so a hosted test can show it without the split view, whose sidebar column the phone-idiom CI simulator keeps hidden.
struct SidebarList: View {
    let model: RootModel

    /// The count a sidebar row announces: unread private messages, or the new Alertes Qualitay.
    private func badge(of destination: SidebarDestination) -> Int {
        switch destination {
        case .tab(.messages): model.unreadPrivateMessages
        case .plus(let entry): model.badge(for: entry)
        default: 0
        }
    }

    var body: some View {
        List(selection: selection) {
            ForEach(SidebarDestination.sections, id: \.self) { section in
                Section {
                    ForEach(section.destinations, id: \.self) { destination in
                        Label(destination.title, systemImage: destination.symbol)
                            .foregroundStyle(
                                destination == .plus(.deleteAccount) ? AnyShapeStyle(Color.red) : AnyShapeStyle(.primary)
                            )
                            .densityRowMargin()
                            .badge(badge(of: destination))
                            .tag(destination)
                            .listLookRow(isSelected: destination == model.sidebarDestination, role: .destination)
                    }
                } header: {
                    Text(section.title).densityHeaderMargin()
                }
            }
        }
        // The canonical list look (#1627, operator 2026-12-02 on #572): each section is the rounded card of every other list, and a
        // selected row's tint (`listLookRow`) is clipped to its shape, so no square corner sticks out of the first or last row.
        .listLook()
        .navigationTitle("Hardware.fr")
        // Legacy's sidebar column, in both splits (`MainWindow.swift:1903` @ 87fe0d1c).
        .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 280)
    }

    /// A sidebar list selects an optional; deselecting keeps the current destination, and the row already shown reloads its list (#426).
    private var selection: Binding<SidebarDestination?> {
        Binding(get: { model.sidebarDestination }, set: { if let new = $0 { model.selectFromSidebar(new) } })
    }
}

/// Opens the topic a Bookmarks or Alertes Qualitay row names as the entry's reader (`RootModel.detailReaders`): set on the content
/// column of the split (#685), where the reader shows beside the list, and on the Plus tab of the tab bar (`PlusStackReader`),
/// where it is pushed over the list; nil on a plain stack.
struct OpenTopicInDetail {
    let open: @MainActor (ReaderTarget, String) -> Void
    /// Empties the detail column (a deleted bookmark it showed, LOT-132).
    var close: @MainActor () -> Void = {}
    /// The reader shows beside the list (the split's detail column, where the row opened stays selected), not over it.
    var besideTheList = true

    @MainActor
    func callAsFunction(_ target: ReaderTarget, title: String) { open(target, title) }
}

extension EnvironmentValues {
    /// How a list beside the detail column opens a topic there; nil when the list has no detail column.
    @Entry var openTopicInDetail: OpenTopicInDetail?
}

/// The content column of Bookmarks and Alertes Qualitay: the entry's list in its own stack, a new one per entry, every screen of
/// which (pushed ones too) can open a topic in the detail column.
struct PlusListColumn<Content: View>: View {
    let entry: PlusEntry
    let opener: OpenTopicInDetail
    @ViewBuilder var content: Content

    var body: some View {
        ThemedNavigationStack { content }
            .id(entry)
            .environment(\.openTopicInDetail, opener)
    }
}

/// The detail column of Bookmarks and Alertes Qualitay: the topic a row opened, in its own stack for the readers a link pushes
/// (LOT-137), or legacy's placeholder until one is.
private struct PlusDetailColumn: View {
    let entry: PlusEntry
    let model: RootModel
    let environment: AppEnvironment

    var body: some View {
        if let reader = model.detailReaders[entry] {
            // A newly opened topic is a new root with nothing above it, as legacy resets the detail (`detailNavigationResetToken`).
            ReaderColumnStack(
                id: ObjectIdentifier(reader), model: reader, services: environment.reader, composer: environment.composer
            ) {
                TopicReaderView(
                    model: reader, services: environment.reader, composer: environment.composer, linksPushOnColumn: true
                )
                .hideListColumnToolbarItem()
            }
        } else if let placeholder = entry.detailPlaceholder {
            DetailPlaceholderView(placeholder: placeholder)
        }
    }
}

/// The category list opening its topics in the same column, so the reader keeps the detail column.
private struct CategoriesSidebarColumn: View {
    @Bindable var navigation: NavigationModel
    let composer: ComposerServices?
    /// On the category list and, after its back button, on the topic list pushed over it (`SidebarAccountMenu`).
    let showsAccountMenu: Bool

    var body: some View {
        ThemedNavigationStack {
            ForumListView(navigation: navigation)
                .accountMenuToolbarItem(isShown: showsAccountMenu)
                .navigationDestination(item: $navigation.selectedSource) { source in
                    TopicListView(
                        model: navigation.topicList(for: source), selection: $navigation.selectedTopic, filtering: navigation.filtering,
                        composer: composer, open: { navigation.open($0, at: $1) }, scope: navigation.scope(for: source),
                        showsAccountMenu: showsAccountMenu
                    )
                    // A new view per source, as the tabs' `TopicsColumn` has: the « Sous-forum » picker replaces the source while
                    // this list is shown, and the load task of the first one would not run for the new model (#1403).
                    .id(source)
                    .appScreenBackground()
                }
        }
    }
}

/// The iPhone Duo's inner screen in portrait is too narrow for the list beside the topic: once a topic is open it takes the full
/// width, and landscape shows list and topic again (legacy `prefersDetailOnlyTopic`, decision of 2026-11-01 in legacy,
/// `MainWindow.swift:1390-1396` @ 87fe0d1c). An iPad never takes the topic alone by itself, but the rule that brings the list
/// back when the topic goes applies to it too, as legacy's `ensureVisibleIPadListIfNeeded` (`:2281-2290`).
enum DuoSplitColumns {
    /// What the column visibility is decided on, compared between two updates.
    struct Layout: Equatable {
        var detailOnlyTopic: Bool
        var topic: String?
        var destination: SidebarDestination
        /// The selections made so far (`RootModel.splitSelectionCount`): a tap on the topic already open changes nothing else, yet
        /// legacy's `selectTopic` closes the list column on it (`MainWindow.swift:2213-2217` @ 87fe0d1c, #1852).
        var selections = 0
        /// The category listed on Catégories (`RootModel.splitCategory`).
        var category: String?
        /// `RootModel.splitListRequests`.
        var listRequests = 0

        var hasTopic: Bool { topic != nil }

        /// What the split root reads from `model` for its column visibility.
        @MainActor
        init(model: RootModel, detailOnlyTopic: Bool) {
            self.init(
                detailOnlyTopic: detailOnlyTopic, topic: model.splitDetailTopic, destination: model.sidebarDestination,
                selections: model.splitSelectionCount, category: model.splitCategory, listRequests: model.splitListRequests
            )
        }

        init(
            detailOnlyTopic: Bool, topic: String?, destination: SidebarDestination, selections: Int = 0, category: String? = nil,
            listRequests: Int = 0
        ) {
            self.detailOnlyTopic = detailOnlyTopic
            self.topic = topic
            self.destination = destination
            self.selections = selections
            self.category = category
            self.listRequests = listRequests
        }
    }

    /// Whether the split root shows its topic alone: a `.phone` (only the unfolded Duo has the split root) held in portrait.
    static func prefersDetailOnlyTopic(idiom: UIUserInterfaceIdiom, isPortrait: Bool) -> Bool {
        idiom == .phone && isPortrait
    }

    /// `current` with the list column back when a list destination's detail is empty: a placeholder is never shown alone (legacy
    /// `ensureVisibleIPadListIfNeeded`, `:2281-2290`, when the split appears and when a size class changes). `listIsOverlay` false keeps
    /// `current`: a hide-all the user just made where the columns are tiled stays theirs until then, while the Duo's portrait overlay
    /// brings the list back at once, the system writing that value itself (#1872). Not for Réglages, Crédits…, whose detail is the
    /// screen itself.
    static func listEnsured(
        _ current: NavigationSplitViewVisibility, hasTopic: Bool, destination: SidebarDestination, listIsOverlay: Bool
    ) -> NavigationSplitViewVisibility {
        current == .detailOnly && !hasTopic && listIsOverlay && usesList(destination) ? .doubleColumn : current
    }

    /// Whether the destination's content column is a list that the detail's placeholder asks a choice from.
    static func usesList(_ destination: SidebarDestination) -> Bool {
        switch destination {
        case .tab(.categories), .tab(.favorites), .tab(.messages): true
        case .plus(let entry): entry.usesTopicList
        case .tab(.more): false
        }
    }

    /// The visibility after the layout went from `old` to `new`. A destination without a list leaves it: its split has its own columns.
    /// Another list, a category opened or left, or a list asked for by a notification: list and topic, whatever was shown
    /// (`setIPadSidebarDestination`, `:2114-2138`; `showTopicsForForum`, `showCategoriesRoot`, `:2221-2241`; `showMessagesList`,
    /// `:1641-1643`).
    static func visibility(
        _ current: NavigationSplitViewVisibility, from old: Layout, to new: Layout
    ) -> NavigationSplitViewVisibility {
        guard usesList(new.destination) else { return current }
        return visibility(
            current, detailOnlyTopic: new.detailOnlyTopic, wasDetailOnlyTopic: old.detailOnlyTopic, hasTopic: new.hasTopic,
            listChanged: old.destination != new.destination || old.category != new.category || old.listRequests != new.listRequests
        )
    }

    /// The rule: with a topic open under the Duo portrait rule, the topic alone (`selectTopic`, `:2215-2217`; `onChange(of:
    /// prefersDetailOnlyTopic)`, `:1755-1762`; `:2128-2131`). Another list, or the rule no longer applying to an open topic (landscape):
    /// list and topic. The topic alone with no topic left: the list again (`ensureVisibleIPadListIfNeeded`, `:1750-1754`). Anything else
    /// keeps the user's choice. `hasTopic` means the detail shows a reader, never a placeholder (`RootModel.splitDetailTopic`).
    static func visibility(
        _ current: NavigationSplitViewVisibility, detailOnlyTopic: Bool, wasDetailOnlyTopic: Bool, hasTopic: Bool,
        listChanged: Bool = false
    ) -> NavigationSplitViewVisibility {
        if detailOnlyTopic && hasTopic { return .detailOnly }
        if listChanged || (hasTopic && wasDetailOnlyTopic) { return .doubleColumn }
        return current == .detailOnly && !hasTopic ? .doubleColumn : current
    }
}
