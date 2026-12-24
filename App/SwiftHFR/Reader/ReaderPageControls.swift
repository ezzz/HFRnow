import HFRModels
import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (bottom bar :5639-5690, `shouldShowBottomRefreshButton` and
// `shouldPromoteBottomNextPageButton` :4972-4978, `pageChoiceMenuItems` and `pageChoiceMenuFinalTargets` :5019-5046,
// `topicBottomBarButtonStyle` :7372-7386) @ 87fe0d1c. Differences: the filled › / « Actualiser » of the page's end are ported (#1830)
// as an opaque capsule labelled black or white by
// contrast (legacy: `.glassProminent`, white label, :7372-7386), see `ReaderProminentStyle`;
// no "N / M" page bubble, as legacy's bar (#1898); the bottom refresh comes at
// the end of the page, the top refresh stays and the bottom one is the same button (`ReaderRefreshButton`); "Page …" opens the page
// sheet (`ReaderPageSheet`); under a visible tab bar (a foldable's inner screen; on a Pro Max in landscape, the Plus tab's
// readers since #431 hid it in the others, #649) the controls are a strip above it, as the lists' pager (#565); ‹ › and
// refresh + reply are two pills (operator, #961); where the iPhone Duo lays the bars in its side column (cover screen, inner screen
// in landscape) the rail keeps ‹ › and reply only and the end adds no second refresh (operator, #1419, #1418). GAP-060.
/// The reader's bottom bar, topic and private conversation alike (#836): ‹ ›, then at the end of the page the refresh, and the
/// reply button; two pills (#961): ‹ ›, refresh + reply. As legacy, the one primary action
/// at the end of a page is filled with the accent: › when a next page exists, « Actualiser » at the end of the last page
/// (`State.prominent`, #1830, operator 2026-12-09; it reverses #965's « no pill is filled »). Elsewhere an arrow is accent only when
/// its move exists, grey and disabled otherwise (#965).
enum ReaderBottomBar {
    /// What the bar shows for one scroll position.
    struct State: Equatable {
        var showsRefresh: Bool
        /// A move to the previous / next page exists (#965): ‹ is greyed and disabled on the first page, › on the last.
        var canGoPrevious: Bool
        var canGoNext: Bool
        /// The reply button is drawn (setting and login allow it), active or greyed « Sujet fermé » (#1650).
        var showsReply = true
        /// Where the controls go; the one input, with the end of the page, of what each container holds (`bar`, `strip`).
        var placement: Placement = .bottomBar
        /// The one control filled with the accent (#1830, legacy `shouldPromoteBottomNextPageButton` /
        /// `shouldShowBottomRefreshButton`): › at the end of a page that has a next one, refresh at the end of the last page,
        /// nil mid-page (and in the side rail at the end of the last page, which has no second refresh, #1418).
        var prominent: Control?

        /// The pills, left to right (#961): ‹ › on the left, refresh and reply on the right. An empty pill is not drawn.
        var leading: [Control] { [.previous, .next] }
        /// ‹ and › are two pills at the end of the page and one shared pill mid-page (#965); the side rail keeps one layout all along
        /// (#1418), so there a filled › stays in the shared pill, as legacy (`MessagesView.swift:5641-5648` @ 87fe0d1c).
        var separatesArrows: Bool { showsRefresh }
        var previousTint: ArrowTint { canGoPrevious ? .accent : .grey }
        var nextTint: ArrowTint { canGoNext ? .accent : .grey }
        var trailing: [Control] { (showsRefresh ? [.refresh] : []) + (showsReply ? [.reply] : []) }

        /// What the system bar holds (`ReaderPageControls`): every pill under a plain bottom bar and in a side column (#1419);
        /// nothing beside a visible tab bar (the strip has them).
        var bar: Pills {
            switch placement {
            case .bottomBar, .rail: Pills(leading: leading, trailing: trailing)
            case .inset: Pills()
            }
        }

        /// What the strip under the page holds (`ReaderPageStrip`): every pill beside a visible tab bar (#649), nothing elsewhere.
        var strip: Pills {
            switch placement {
            case .bottomBar, .rail: Pills()
            case .inset: Pills(leading: leading, trailing: trailing)
            }
        }
    }

    /// The controls of one container, as its pills.
    struct Pills: Equatable {
        var leading: [Control] = []
        var trailing: [Control] = []
        var isEmpty: Bool { leading.isEmpty && trailing.isEmpty }
    }

    /// The colour of an arrow (#965): the accent only when its move is possible, grey otherwise. The filled one is `State.prominent`.
    enum ArrowTint: Equatable { case accent, grey }

    /// One control of the bar.
    enum Control: Hashable { case previous, next, refresh, reply }

    /// `atPageEnd`: the page's end is on screen (legacy `isWebContentAtBottom`).
    /// In the side rail (`placement` `.rail`, #1418) no second « Actualiser » comes at the end: the top one is in the same column.
    /// The one place that decides what the end of the page adds, and to which container (`State.bar`, `State.strip`).
    static func state(
        currentPage: Int, maxPage: Int, atPageEnd: Bool, showsReply: Bool = true, placement: Placement = .bottomBar
    ) -> State {
        return State(
            showsRefresh: atPageEnd && placement != .rail,
            canGoPrevious: currentPage > 1, canGoNext: currentPage < maxPage,
            showsReply: showsReply, placement: placement,
            prominent: prominent(currentPage: currentPage, maxPage: maxPage, atPageEnd: atPageEnd, placement: placement)
        )
    }

    /// The control filled with the accent: nothing mid-page; at the end, › while a next page exists, else « Actualiser » when the
    /// bar draws one (not in the side rail, #1418).
    static func prominent(currentPage: Int, maxPage: Int, atPageEnd: Bool, placement: Placement) -> Control? {
        guard atPageEnd else { return nil }
        if currentPage < maxPage { return .next }
        return placement == .rail ? nil : .refresh
    }

    /// Where the controls go (#649): the system bottom bar of a reader beside a visible tab bar lands in the floating tab bar's
    /// frame (an iPhone regular in both dimensions; the Plus tab's readers on a Pro Max in landscape), so they become a strip
    /// inset above it.
    /// `.rail`: wherever iOS lays the bar items in the system's column on the side (`PhoneDisplayPolicy.barsInSideColumn`: the
    /// iPhone Duo cover screen, and its inner screen in landscape beside the split, #1419). The column holds the same items all
    /// along (‹ › and reply under the top « Actualiser » and « … »): one owner per control, and no control that changes the page's
    /// bottom inset when the end comes (the end is measured against it).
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
        if let filter = buttons.model.postFilter {
            // The filter mode has « Résultats suivants » alone, centred (`MessagesView.swift:5610-5626` @ 87fe0d1c, #2031).
            if buttons.placement != .inset {
                ToolbarSpacer(.flexible, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) {
                    FilteredPostsNextButton(model: buttons.model, filter: filter, isInRail: buttons.placement == .rail)
                }
                ToolbarSpacer(.flexible, placement: .bottomBar)
            }
        } else if let page = buttons.model.page, !buttons.state(page).bar.isEmpty {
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
            // A flexible spacer splits the glass into one pill per group (#961).
            ToolbarSpacer(.flexible, placement: .bottomBar)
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

/// The glass strip under the page: draws `State.strip` (every pill above a visible tab bar, #649; nothing under the system bottom
/// bar or beside a side column).
struct ReaderPageStrip: View {
    let buttons: ReaderPageButtons

    var body: some View {
        if let filter = buttons.model.postFilter {
            if buttons.placement == .inset {
                FilteredPostsNextButton(model: buttons.model, filter: filter, isInRail: false).padding(.vertical, 4)
            }
        } else if let page = buttons.model.page, !buttons.state(page).strip.isEmpty {
            let state = buttons.state(page)
            HStack {
                HStack {
                    ForEach(state.strip.leading, id: \.self) { buttons.view(for: $0, page: page, state: state) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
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
    /// Opens the "Page numéro" sheet.
    let askPage: () -> Void
    /// The reply button (`ReaderReplyButton`); nil draws none (hidden setting, logged out).
    let replyButton: ReaderReplyButton?
    /// The reader's one refresh, also behind the top bar's button.
    let refresh: @MainActor () async -> Void
    /// Where the controls go: in the side rail the end of the page adds no second refresh (#1418).
    var placement: ReaderBottomBar.Placement = .bottomBar
    /// `reply_button_behavior`: what a failed prefill of the reply does (#1722).
    var replyBehavior = ReplyButtonBehavior.quick

    func state(_ page: ReaderPage) -> ReaderBottomBar.State {
        ReaderBottomBar.state(
            currentPage: page.currentPage, maxPage: page.maxPage, atPageEnd: atPageEnd, showsReply: replyButton != nil,
            placement: placement
        )
    }

    /// One control of the bar: both placements draw their pills from the state's lists (#961).
    @ViewBuilder
    func view(for control: ReaderBottomBar.Control, page: ReaderPage, state: ReaderBottomBar.State) -> some View {
        switch control {
        case .previous: previous(page, state: state)
        case .next: next(page, state: state)
        case .refresh: refreshButton(isProminent: state.prominent == .refresh)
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

    /// Greyed and disabled on the last page (#965). The filled one (#1830) has no foreground style of its own: its pill draws the label.
    @ViewBuilder
    func next(_ page: ReaderPage, state: ReaderBottomBar.State) -> some View {
        let button = Button("Page suivante", systemImage: "chevron.forward") {
            Task { await model.goToPage(page.currentPage + 1) }
        }
        if state.prominent == .next {
            button.readerProminent(true).disabled(!state.canGoNext || blocked)
        } else {
            button.foregroundStyle(Self.color(state.nextTint, enabled: !blocked)).disabled(!state.canGoNext || blocked)
        }
    }

    /// The arrow's colour (#965): accent when its move exists. A filled pill (`.readerProminent`) draws its own label colour, so a
    /// foreground style here would override it: none on the prominent one.
    private static func color(_ tint: ReaderBottomBar.ArrowTint, enabled: Bool) -> Color {
        tint == .accent && enabled ? .accentColor : .secondary
    }

    /// A page loading, or an open composer: the arrows are disabled, so they are grey too.
    private var blocked: Bool { model.isLoading || model.suspendsPageInteractions }

    func refreshButton(isProminent: Bool = false) -> some View {
        ReaderRefreshButton(model: model, refresh: refresh, isProminent: isProminent)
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
            Button(button.title, systemImage: button.symbol) { Task { await model.requestReply(replyBehavior) } }
                .disabled(model.isLoadingQuote || model.suspendsPageInteractions)
        }
    }
}

/// "Actualiser": one button for the top bar and the end of the page (#820), so both run the same refresh.
struct ReaderRefreshButton: View {
    let model: TopicReaderModel
    let refresh: @MainActor () async -> Void
    /// Filled with the accent: the bar's primary action at the end of the last page (#1830).
    var isProminent = false

    var body: some View {
        Button { Task { await refresh() } } label: { Label("Actualiser", systemImage: "arrow.clockwise") }
            .readerProminent(isProminent)
            .disabled(model.isLoading || model.suspendsPageInteractions)
    }
}
