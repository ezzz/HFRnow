import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (bottom bar :5639-5690, `shouldShowBottomRefreshButton` and
// `shouldPromoteBottomNextPageButton` :4972-4978, `pageChoiceMenuItems` and `pageChoiceMenuFinalTargets` :5019-5046,
// `topicBottomBarButtonStyle` :7372-7386) @ 87fe0d1c. Differences: the "N / M" page bubble of SwiftHFR (#820, 2026-11-15) is off by
// default since #1690 (operator, 2026-12-07) and comes back with Réglages › Expérimental › « Pastille de page »
// (`Experimental/PageBubble/`): then only at the end of the page, with the bottom refresh; the top refresh stays and the bottom one
// is the same button (`ReaderRefreshButton`); VoiceOver keeps the bubble at all times when it is on; "Page …" opens the page
// sheet (`ReaderPageSheet`); under a visible tab bar (a foldable's inner screen; on a Pro Max in landscape, the Plus tab's
// readers since #431 hid it in the others, #649) the controls are a strip above it, as the lists' pager (#565); at the end of a
// page the bubble is its own pill between
// ‹ › and refresh + reply (operator, #961); where the iPhone Duo lays the bars in its side column (cover screen, inner screen in
// landscape) the rail keeps ‹ › and reply only, the bubble is a pill at the bottom and the end adds no second refresh (operator,
// #1419, #1418). GAP-060.
/// The reader's bottom bar, topic and private conversation alike (#836): ‹ ›, then at the end of the page the page bubble and
/// the refresh, and the reply button; three pills (#961): ‹ ›, the bubble alone, refresh + reply. Legacy fills › (and the refresh)
/// with the accent; here no pill is filled, and an arrow is accent only when its move exists, grey and disabled otherwise (#965).
enum ReaderBottomBar {
    /// What the bar shows for one scroll position.
    struct State: Equatable {
        var showsPageBubble: Bool
        var showsRefresh: Bool
        /// A move to the previous / next page exists (#965): ‹ is greyed and disabled on the first page, › on the last.
        var canGoPrevious: Bool
        var canGoNext: Bool
        /// The reply button is drawn (setting and login allow it), active or greyed « Sujet fermé » (#1650).
        var showsReply = true
        /// Where the controls go; the one input, with the end of the page, of what each container holds (`bar`, `strip`).
        var placement: Placement = .bottomBar
        /// Réglages › Expérimental › « Pastille de page » is on (#1690): the bubble can come, and the rail's strip keeps its height.
        var offersPageBubble = false

        /// The three pills, left to right (#961): ‹ › on the left, the "N / M" bubble alone and centred, refresh and reply on
        /// the right. An empty pill is not drawn, and the bubble keeps its own pill with or without the others.
        var leading: [Control] { [.previous, .next] }
        var centre: [Control] { showsPageBubble ? [.pageBubble] : [] }
        /// ‹ and › are two pills at the end of the page and one shared pill mid-page (#965).
        var separatesArrows: Bool { showsRefresh }
        var previousTint: ArrowTint { canGoPrevious ? .accent : .grey }
        var nextTint: ArrowTint { canGoNext ? .accent : .grey }
        var trailing: [Control] { (showsRefresh ? [.refresh] : []) + (showsReply ? [.reply] : []) }

        /// What the system bar holds (`ReaderPageControls`): every pill under a plain bottom bar; in a side column the same
        /// items mid page and at the end, without the bubble (#1419); nothing beside a visible tab bar (the strip has them).
        var bar: Pills {
            switch placement {
            case .bottomBar: Pills(leading: leading, centre: centre, trailing: trailing)
            case .rail: Pills(leading: leading, centre: [], trailing: trailing)
            case .inset: Pills()
            }
        }

        /// What the strip under the page holds (`ReaderPageStrip`): every pill beside a visible tab bar (#649), the bubble alone
        /// in a side column, nothing under a plain bottom bar.
        var strip: Pills {
            switch placement {
            case .bottomBar: Pills()
            case .rail: Pills(leading: [], centre: centre, trailing: [])
            case .inset: Pills(leading: leading, centre: centre, trailing: trailing)
            }
        }

        /// The strip keeps one height whatever it holds (#1419): beside a side column it holds only the bubble, which the end
        /// brings, and the page's end is measured above the strip, so a strip that came with the bubble moved the end it
        /// depends on. The other strip (#649) holds ‹ › at all times, one row high. The system bar has one height by itself.
        /// EXPERIMENTAL(pageBubble, #1690): only with the option; without the bubble the rail has no strip at all.
        var stripKeepsHeight: Bool { placement == .rail && offersPageBubble }
    }

    /// The controls of one container, as its three pills.
    struct Pills: Equatable {
        var leading: [Control] = []
        var centre: [Control] = []
        var trailing: [Control] = []
        var isEmpty: Bool { leading.isEmpty && centre.isEmpty && trailing.isEmpty }
    }

    /// The colour of an arrow (#965): the accent only when its move is possible, grey otherwise. No pill is filled with the accent.
    enum ArrowTint: Equatable { case accent, grey }

    /// One control of the bar.
    enum Control: Hashable { case previous, next, pageBubble, refresh, reply }

    /// `atPageEnd`: the page's end is on screen (legacy `isWebContentAtBottom`). With the bubble option on, VoiceOver users get
    /// the bubble everywhere: hiding it is visual only (#820).
    /// In the side rail (`placement` `.rail`, #1418) no second « Actualiser » comes at the end: the top one is in the same column.
    /// The one place that decides what the end of the page adds, and to which container (`State.bar`, `State.strip`).
    /// `pageBubble`: Réglages › Expérimental › « Pastille de page » (#1690), off by default, on by default on the iPhone Duo (#1831).
    static func state(
        currentPage: Int, maxPage: Int, atPageEnd: Bool, voiceOver: Bool, showsReply: Bool = true, placement: Placement = .bottomBar,
        pageBubble: Bool = false
    ) -> State {
        return State(
            // EXPERIMENTAL(pageBubble, #1690): replaces « atPageEnd || voiceOver », which drew the bubble for everyone.
            showsPageBubble: PageBubbleOption.shows(isOn: pageBubble, atPageEnd: atPageEnd, voiceOver: voiceOver),
            showsRefresh: atPageEnd && placement != .rail,
            canGoPrevious: currentPage > 1, canGoNext: currentPage < maxPage,
            showsReply: showsReply, placement: placement, offersPageBubble: pageBubble
        )
    }

    /// Where the controls go (#649): the system bottom bar of a reader beside a visible tab bar lands in the floating tab bar's
    /// frame (an iPhone regular in both dimensions; the Plus tab's readers on a Pro Max in landscape), so they become a strip
    /// inset above it, as `PagerPlacement` does for lists.
    /// `.rail`: wherever iOS lays the bar items in the system's column on the side (`PhoneDisplayPolicy.barsInSideColumn`: the
    /// iPhone Duo cover screen, and its inner screen in landscape beside the split, #1419). The column holds the same items all
    /// along (‹ › and reply under the top « Actualiser » and « … »), and the "N / M" bubble, a text that iOS moved to a bottom
    /// bar of its own, is a glass pill at the bottom (`ReaderPageStrip`): one owner per control,
    /// and no control that changes the page's bottom inset when the end comes (the end is measured against it).
    enum Placement: Equatable { case bottomBar, inset, rail }

    static func placement(rootHasTabBar: Bool, tabBar: Visibility, sideColumn: Bool = false) -> Placement {
        if rootHasTabBar && tabBar != .hidden { return .inset }
        return sideColumn ? .rail : .bottomBar
    }
}

extension ToolbarContent {
    /// `visibilityPriority(.high)` where the system has it (iOS 27.0+, LOT-186); on iOS 26 the item keeps the default priority (#1688).
    fileprivate func highVisibilityPriority() -> some ToolbarContent {
        // Explicit returns (SE-0360), not a builder: ToolbarContentBuilder's `buildLimitedAvailability` only takes
        // `CustomizableToolbarContent`, and the iOS 27 type must not leak into the iOS 26 signature.
        // `#if IOS27_SDK` (Shared.xcconfig, #1740): the iOS 26 SDK does not declare `visibilityPriority`.
        #if IOS27_SDK
        if #available(iOS 27, *) { return visibilityPriority(.high) }
        #endif
        return self
    }
}

/// The reader's bottom controls as system bottom-bar items (Liquid Glass over the page; in the system's side column on the
/// iPhone Duo): draws `State.bar`, nothing of its own.
struct ReaderPageControls: ToolbarContent {
    let buttons: ReaderPageButtons

    var body: some ToolbarContent {
        if let page = buttons.model.page, !buttons.state(page).bar.isEmpty {
            let state = buttons.state(page)
            let bar = state.bar
            if state.separatesArrows {
                ToolbarItem(placement: .bottomBar) { buttons.view(for: .previous, page: page, state: state) }
                    .highVisibilityPriority()
                ToolbarSpacer(.fixed, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) { buttons.view(for: .next, page: page, state: state) }
                    .highVisibilityPriority()
            } else {
                ToolbarItemGroup(placement: .bottomBar) {
                    ForEach(bar.leading, id: \.self) { buttons.view(for: $0, page: page, state: state) }
                }
                .highVisibilityPriority()
            }
            // Flexible spacers split the glass into one pill per group (#961). The system bar centres the bubble between its two
            // neighbours, not on the screen, and at the end of a page the left side is two pills against one on the right: expect
            // it off-centre (device check, #961). The strip below is exact.
            ToolbarSpacer(.flexible, placement: .bottomBar)
            if !bar.centre.isEmpty {
                ToolbarItem(placement: .bottomBar) {
                    ForEach(bar.centre, id: \.self) { buttons.view(for: $0, page: page, state: state) }
                }
                ToolbarSpacer(.flexible, placement: .bottomBar)
            }
            if !bar.trailing.isEmpty {
                // High priority for the pill as a whole: refresh and reply are the last to be dropped when the bar is short.
                ToolbarItemGroup(placement: .bottomBar) {
                    ForEach(bar.trailing, id: \.self) { buttons.view(for: $0, page: page, state: state) }
                }
                .highVisibilityPriority()
            }
        }
    }
}

/// The glass strip under the page: draws `State.strip` (every pill above a visible tab bar, #649; the "N / M" bubble alone (with the
/// option, #1690) beside a side column, #1419; nothing under the system bottom bar), at one height when `State.stripKeepsHeight`.
/// Under an open docked composer it is gone, kept height included, as the system bar is (#1569): it sat between the bar and the
/// keyboard, a band of 52 pt on the iPhone Duo's cover screen.
struct ReaderPageStrip: View {
    let buttons: ReaderPageButtons
    /// The strip's height when it keeps one, whatever it shows: a glass pill of body text with its margin.
    @ScaledMetric(relativeTo: .body) private var keptHeight: CGFloat = 44
    /// Réglages › Expérimental (#903); nil keeps each option's default.
    @Environment(ExperimentalSettings.self) private var experimental: ExperimentalSettings?
    /// The idiom `RootLayout` decided for the scene; nil outside the roots (`ComposerPlacement.isPhone`).
    @Environment(\.rootLayoutIdiom) private var rootIdiom: UIUserInterfaceIdiom?
    @Environment(\.themeAppearance) private var appearance

    /// What lies behind the strip (#1622): the reader's page colour for the theme, the one the web view's layer shows
    /// (`ReaderWebController.applyUnderPageBackground`), so the strip continues the page instead of showing what is under the
    /// reader (black); clear over Noël abusé's drawn backdrop, which shows through (#1617). A dynamic colour: a flip of light and
    /// dark changes a value, not the view's identity.
    static func backdrop(for theme: ThemeAppearance) -> Color { Color(uiColor: theme.readerBackground) }

    var body: some View {
        // EXPERIMENTAL(modernComposer, #904): replaces the strip by the docked composer while it is open (#1569).
        if ReaderComposerGuard.hidesBottomBar(
            placement: .reader(experimental: experimental, rootIdiom: rootIdiom), composerIsOpen: buttons.model.suspendsPageInteractions
        ) {
            EmptyView()
        } else if let page = buttons.model.page, buttons.state(page).stripKeepsHeight {
            let state = buttons.state(page)
            // One height mid page and at the end (review of #1479): the page's end is measured above this strip.
            Color.clear
                .frame(height: keptHeight)
                .overlay {
                    ForEach(state.strip.centre, id: \.self) { buttons.view(for: $0, page: page, state: state) }
                        .buttonStyle(.glass)
                }
                .padding(.vertical, 4)
                // Only while it holds the bubble (the page's end): mid page the page still runs under the empty strip (LOT-186).
                .background(state.strip.centre.isEmpty ? Color.clear : Self.backdrop(for: appearance), ignoresSafeAreaEdges: .bottom)
        } else if let page = buttons.model.page, !buttons.state(page).strip.isEmpty {
            let state = buttons.state(page)
            HStack {
                HStack {
                    ForEach(state.strip.leading, id: \.self) { buttons.view(for: $0, page: page, state: state) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(state.strip.centre, id: \.self) { buttons.view(for: $0, page: page, state: state) }
                HStack {
                    ForEach(state.strip.trailing, id: \.self) { buttons.view(for: $0, page: page, state: state) }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .padding(.horizontal)
            .padding(.vertical, 4)
            // No backdrop here (#1622, review round 2): above a visible tab bar the page scrolls under these pills all along and
            // shows through their glass (LOT-186, #649).
        }
    }
}

/// The buttons of the bottom bar, built once for both placements.
@MainActor
struct ReaderPageButtons {
    let model: TopicReaderModel
    /// The page's end is on screen (`reader.js` reports it).
    let atPageEnd: Bool
    let voiceOver: Bool
    /// Opens the "Page numéro" sheet.
    let askPage: () -> Void
    /// The reply button (`ReaderReplyButton`); nil draws none (hidden setting, logged out).
    let replyButton: ReaderReplyButton?
    /// The reader's one refresh, also behind the top bar's button.
    let refresh: @MainActor () async -> Void
    /// Where the controls go: in the side rail the end of the page adds no second refresh (#1418).
    var placement: ReaderBottomBar.Placement = .bottomBar
    /// Réglages › Expérimental › « Pastille de page » is on (#1690).
    var pageBubble = false

    func state(_ page: ReaderPage) -> ReaderBottomBar.State {
        ReaderBottomBar.state(
            currentPage: page.currentPage, maxPage: page.maxPage, atPageEnd: atPageEnd, voiceOver: voiceOver,
            showsReply: replyButton != nil, placement: placement, pageBubble: pageBubble
        )
    }

    /// One control of the bar: both placements draw their pills from the state's lists (#961).
    @ViewBuilder
    func view(for control: ReaderBottomBar.Control, page: ReaderPage, state: ReaderBottomBar.State) -> some View {
        switch control {
        case .previous: previous(page, state: state)
        case .next: next(page, state: state)
        case .pageBubble: bubble(page)
        case .refresh: refreshButton()
        case .reply: reply()
        }
    }

    /// Legacy ‹ opens the previous page at its last message (`navigateToPreviousPageFromBottomButton`, :4960-4964).
    /// Greyed and disabled on the first page (#965); VoiceOver announces a disabled button as dimmed, wording to check on a device.
    func previous(_ page: ReaderPage, state: ReaderBottomBar.State) -> some View {
        Button("Page précédente", systemImage: "chevron.backward") {
            Task { await model.goToPage(page.currentPage - 1, atLastMessage: true) }
        }
        .foregroundStyle(Self.color(state.previousTint, enabled: !blocked))
        .disabled(!state.canGoPrevious || blocked)
    }

    /// Greyed and disabled on the last page (#965).
    func next(_ page: ReaderPage, state: ReaderBottomBar.State) -> some View {
        Button("Page suivante", systemImage: "chevron.forward") {
            Task { await model.goToPage(page.currentPage + 1) }
        }
        .foregroundStyle(Self.color(state.nextTint, enabled: !blocked))
        .disabled(!state.canGoNext || blocked)
    }

    /// No solid accent fill on any pill (#965): only an arrow carries the accent.
    private static func color(_ tint: ReaderBottomBar.ArrowTint, enabled: Bool) -> Color {
        tint == .accent && enabled ? .accentColor : .secondary
    }

    /// A page loading, or an open composer: the arrows are disabled, so they are grey too.
    private var blocked: Bool { model.isLoading || model.suspendsPageInteractions }

    func refreshButton() -> some View {
        ReaderRefreshButton(model: model, refresh: refresh)
    }

    /// On a page without an answer form (#1650) the same symbol, greyed and disabled, titled « Sujet fermé »: the bars are icon
    /// only, so the title is what VoiceOver and a long press read.
    @ViewBuilder
    func reply() -> some View {
        let button = replyButton ?? .active(symbol: "plus")
        if button.isClosed {
            Button(button.title, systemImage: button.symbol) {}
                .disabled(true)
                .accessibilityHint("Ce sujet n'accepte plus de réponse")
        } else {
            Button(button.title, systemImage: button.symbol) { Task { await model.requestReply() } }
                .disabled(model.isLoadingQuote || model.suspendsPageInteractions)
        }
    }
}

/// "Actualiser": one button for the top bar and the end of the page (#820), so both run the same refresh.
struct ReaderRefreshButton: View {
    let model: TopicReaderModel
    let refresh: @MainActor () async -> Void

    var body: some View {
        Button { Task { await refresh() } } label: { Label("Actualiser", systemImage: "arrow.clockwise") }
            .disabled(model.isLoading || model.suspendsPageInteractions)
    }
}

/// The page items shared by the bottom "N / M" menu and the top "…" overflow (#582): one list, so the two cannot drift.
struct ReaderPageMenuItems: View {
    let model: TopicReaderModel
    let maxPage: Int
    /// Opens the "Page numéro" sheet.
    let askPage: () -> Void

    var body: some View {
        ForEach(ReaderPageMenu.items(maxPage: maxPage), id: \.self) { item in
            Button(item.title) {
                if let destination = ReaderPageMenu.destination(of: item, maxPage: maxPage) {
                    Task { await model.goToPage(destination.page, atLastMessage: destination.atLastMessage) }
                } else {
                    askPage()
                }
            }
            .disabled(model.isLoading)
        }
    }
}

/// The page choices of the page menus.
enum ReaderPageMenu {
    /// One entry of the menu.
    enum Item: Hashable {
        case page(Int), ask, lastPost

        /// Legacy's labels (`pageChoiceMenuItems`, :5029-5046 @ 87fe0d1c): numbers, not "Première page" / "Dernière page",
        /// so each entry says where it leads (#821).
        var title: String {
            switch self {
            case .page(let number): "Page \(number)"
            case .ask: "Page …"
            case .lastPost: "Dernier post"
            }
        }
    }

    /// Where an item goes; nil for the prompt. "Page N" opens the top of the page, "Dernier post" the last page's last message.
    static func destination(of item: Item, maxPage: Int) -> (page: Int, atLastMessage: Bool)? {
        switch item {
        case .page(let number): (number, false)
        case .ask: nil
        case .lastPost: (maxPage, true)
        }
    }

    /// Legacy order: page 1, the prompt, the last three pages after page 1, the last post; none on a single page.
    static func items(maxPage: Int) -> [Item] {
        guard maxPage > 1 else { return [] }
        return [.page(1), .ask] + finalTargets(maxPage: maxPage).map(Item.page) + [.lastPost]
    }

    /// The last three pages after page 1, without repeats (legacy `pageChoiceMenuFinalTargets`, `MessagesView.swift:5019-5026`
    /// @ 87fe0d1c): `[3, 4, 5]` for 5 pages, `[2]` for 2, none for a single page.
    static func finalTargets(maxPage: Int) -> [Int] {
        guard maxPage > 1 else { return [] }
        return Array(max(2, maxPage - 2)...maxPage)
    }
}
