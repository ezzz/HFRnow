import HFRModels
import HFRStorage
import SwiftUI

// Port of HFRswift/Swift/MPListView.swift (MPListView) @ 2440d79. Differences: logged out, the sign-in prompt of
// `MPListView.swift:588` @ 87fe0d1c (#1317, GAP-037), « Se reconnecter » with a current account;
// paged (legacy shows page 1 only); the conversation opens
// in the reader column (GAP-110); the Tous / MP / MP multiples switch is new (LOT-171, #899), its last position remembered per account.
// LOT-185: the pager (legacy shows page 1 only, no counterpart) is the system bottom bar (`PagerToolbar`); GAP-221.
// #1013: the switch is a row of the list under the large title, so it scrolls away with it.
// GAP-713: no « Actualiser » button, on the iPhone Duo cover screen either (legacy puts one at the bottom of the toolbar column there,
// `MPListView.swift:676` @ 87fe0d1c, drawn at the top, a defect): a pull refreshes the list everywhere (operator, #1239, following
// #1206); the Messages root is never pushed, so the cover screen adds nothing to it.
/// The Messages list: the member's conversations, paged, with pull to refresh. A tap selects a row; the reader shows it.
/// "Nouveau message" opens the new-MP composer (LOT-128) when an account is current and the page links to the form.
struct MessageListView: View {
    let model: MessageListModel
    /// The current account's composer; nil when logged out, which hides "Nouveau message".
    let composer: ComposerServices?
    @State private var newMessage: ReplyComposerModel?
    @State private var titleVisibility = TitleVisibility()
    /// "Page numéro…" of a row menu: the row asked about, and the page typed.
    @State private var pagePrompt: TopicSummary?
    @State private var pageText = ""
    /// What the rows' menus do that this list owns (#1510).
    @State private var rowActions = TopicListRowActions()
    /// The time the rows' relative dates are told against, besides the load's own (`RelativeDateClock`, #1510).
    @State private var labelsNow = Date.distantPast

    var body: some View {
        let loader = model.loader
        // Built here, not in the rows' lazy builders (#1510): the rows' builds read no model property, so a model change reaches
        // them through their values only.
        let actions = updatedRowActions()
        let now = max(loader.loadedAt, labelsNow)
        let rows = loader.value == nil ? [] : model.visibleThreads.enumerated().map { index, thread in
            // EXPERIMENTAL(mpDarkTopic, #858): `showsUnread` replaces `isUnread` (a group left before its last page).
            MessageListRow(
                thread: thread, isUnread: model.showsUnread(thread), flagLabel: model.flagLabel(for: thread),
                isSelected: model.selected == thread, isAlternate: index.isMultiple(of: 2) == false, now: now, model: model,
                actions: actions
            )
        }
        List(selection: Binding(get: { model.selected }, set: { model.selected = $0 })) {
            // #1107: every row of the list takes its look, once for the whole content.
            Group {
                ScreenLargeTitle(title: "Messages", visibility: titleVisibility)
                // A row of the list under the large title, like the category list's filter: it scrolls away with the content (#1013).
                if model.showsSegmentSwitch { MessageSegmentSwitch(model: model) }
                if loader.value != nil {
                    ForEach(rows, id: \.thread.id) { row in
                        // The row background outside the equatable row, beside the tag: set inside it, the dense look's
                        // selection highlight was lost on a later layout pass (#1572).
                        row.equatable().listLookRow(isSelected: row.isSelected, isAlternate: row.isAlternate).tag(row.thread)
                    }
                }
            }
            .listLookRows()
        }
        .listLook() // explicit: legacy's rounded block (#803); the dense look behind « Lignes denses » (#1107)
        .screenTitle("Messages", style: .largeThenPill, visibility: titleVisibility)
        .seasonalScrollTracking()
        .overlay { overlay(loader) }
        .safeAreaInset(edge: .top) {
            // Both can show: a message HFR confirmed stays confirmed when the reload after it fails.
            VStack(spacing: 8) {
                if let confirmation = model.sentConfirmation {
                    ConfirmationBanner(text: confirmation, close: model.clearSentConfirmation)
                }
                if let error = loader.error, loader.value != nil {
                    LoadFailureBanner(error: error, retry: model.retry)
                }
            }
        }
        .onChange(of: model.sentConfirmation) { _, text in
            // The banner is not on the focused element: say what HFR confirmed, once, when it arrives.
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
        .pagerBar(loader.value.map { $0.page > 1 || $0.hasNext } == true ? MessagePageBar(model: model).pager : nil)
        .toolbar {
            if let composer, let target = model.newMessageTarget {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        newMessage = ReplyComposerModel(composing: .newPrivateMessage(target), services: composer)
                    } label: {
                        Label("Nouveau message", systemImage: "square.and.pencil")
                    }
                }
            }
        }
        .coverScreenListActions()
        .sheet(item: $newMessage) { composer in
            ReplyComposerView(model: composer) { reason in
                Task { await model.newMessageDidClose(reason, subject: composer.subject) }
            }
        }
        .modifier(TopicPagePrompt(topic: $pagePrompt, text: $pageText) { topic, opening in
            // The prompt's row is a summary: its conversation is the one the page lists.
            if let thread = loader.value?.threads.first(where: { $0.summary.id == topic.id }) { model.open(thread, at: opening) }
        })
        .pullToRefresh(isRefreshing: model.loader.isLoading) { await model.refresh() }
        .sceneAwareListLoad(model, id: 0)
        .relativeDateClock($labelsNow, clock: model.loader.clock)
        // Separate from the list's load, which never waits for MPStorage (LOT-130): the flags appear when the copy is read.
        .task { await model.mpStorage?.start() }
        .alert(
            AlertTitles.markUnreadFailed,
            isPresented: Binding(get: { model.actionFailure != nil }, set: { if !$0 { model.actionFailure = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.actionFailure ?? "")
        }
    }

    /// Hands the rows' menus this list's page prompt (« Page numéro… » opens on the row's current page). Not observed: the menus
    /// read it when they open.
    private func updatedRowActions() -> TopicListRowActions {
        rowActions.askPage = { [pageText = $pageText, pagePrompt = $pagePrompt] topic in
            pageText.wrappedValue = "\(TopicQuickActions.suggestedPage(of: topic))"
            pagePrompt.wrappedValue = topic
        }
        return rowActions
    }

    @ViewBuilder
    private func overlay(_ loader: ContentLoader<MessageListContent>) -> some View {
        if let content = loader.value {
            if model.isSearchingSegment, model.visibleThreads.isEmpty {
                ProgressView("Recherche dans « \(model.segment.title) »")
            } else if model.visibleThreads.isEmpty {
                EmptyMessagesView(
                    reason: content.emptyReason ?? .nothing, segment: model.segment,
                    prompt: model.signInPrompt(current:), refresh: model.refresh
                )
            }
        } else {
            ScreenStateView(state: ScreenLoadState(error: loader.error, isLoading: loader.isLoading), retry: model.retry)
        }
    }
}

/// One conversation row with its menu (#1510): a view of values and stable references, equal while what it shows is the same
/// (`.equatable()` at the call site). The menu is `TopicRowMenu`, a view built when it opens.
struct MessageListRow: View {
    let thread: PrivateMessageThread
    let isUnread: Bool
    let flagLabel: String?
    let isSelected: Bool
    let isAlternate: Bool
    /// The time the row's relative date is told against (`TopicListRowState.now`).
    let now: Date
    let model: MessageListModel
    let actions: TopicListRowActions

    var body: some View {
        MessageRowView(thread: thread, isUnread: isUnread, flagLabel: flagLabel, now: now)
            .themedRowText()
            // At the call site, not inside the row: the pill is the list's highlight, the row stays measurable alone (#803).
            .rowPill(MessageRowView.rowTint(isUnread: isUnread))
            // The legacy quick actions, then (#676) "Marquer non lu" and "Supprimer" after a divider.
            .contextMenu {
                TopicRowMenu(topic: thread.summary, context: .privateMessages, open: { _, opening in
                    model.open(thread, at: opening)
                }, askPage: { [actions] topic in actions.askPage(topic) })
            }
    }
}

/// Equal inputs draw the same row.
extension MessageListRow: Equatable {
    nonisolated static func == (lhs: MessageListRow, rhs: MessageListRow) -> Bool {
        lhs.thread == rhs.thread && lhs.isUnread == rhs.isUnread && lhs.flagLabel == rhs.flagLabel && lhs.isSelected == rhs.isSelected
            && lhs.isAlternate == rhs.isAlternate && lhs.now == rhs.now && lhs.model === rhs.model && lhs.actions === rhs.actions
    }
}

private struct EmptyMessagesView: View {
    let reason: EmptyReason
    /// The switch position: the page may hold none of it though later pages exist.
    let segment: MPSegment
    /// Logged out: legacy's prompt with its button instead of a refresh (#1317).
    let prompt: (AccountRow?) -> SignInPrompt?
    let refresh: () async -> Void
    @Environment(AccountsModel.self) private var accounts: AccountsModel?

    var body: some View {
        if let prompt = prompt(accounts?.current) {
            SignInPromptView(prompt: prompt, refresh: refresh)
        } else {
            EmptyStateView(title: title, symbol: symbol, message: message, refresh: refresh)
        }
    }

    private var title: String {
        switch reason {
        case .nothing:
            switch segment {
            case .group: "Aucun MP multiple"
            case .oneToOne: "Aucun MP individuel"
            case .all: "Aucun message privé"
            }
        case .signInRequired: "Connexion requise"
        case .notice: "Rien à afficher"
        }
    }

    private var symbol: String {
        if case .signInRequired = reason { "lock" } else { "envelope" }
    }

    private var message: String? {
        switch reason {
        case .nothing: nil
        case .signInRequired(let notice): notice ?? "Connecte-toi pour lire tes messages privés."
        case .notice(let notice): notice
        }
    }
}

/// The list's pager: « page x / y » (y+ when HFR's pager does not give the real last page) with its menu, and the ‹ › pills.
@MainActor private struct MessagePageBar {
    let model: MessageListModel

    var pager: PagerToolbar {
        PagerToolbar(
            first: .init(enabled: model.canGoToPrevious) { Task { await model.goToFirstPage() } },
            previous: .init(enabled: model.canGoToPrevious) { Task { await model.goToPreviousPage() } },
            next: .init(enabled: model.canGoToNext) { Task { await model.goToNextPage() } },
            last: .init(enabled: model.canGoToLast) { Task { await model.goToLastPage() } },
            status: .pageOf(model.currentPage, model.pageCount, isExact: model.pageCountIsExact),
            jump: { jump in Task { await model.perform(jump) } },
            isLoading: model.loader.isLoading
        )
    }
}

/// The Tous / MP / MP multiples switch, each segment with its own unread count (page-bounded).
private struct MessageSegmentSwitch: View {
    let model: MessageListModel

    var body: some View {
        // Its own section, like the large title above it: a loose row would share the implicit section and take the first
        // conversation's rounded top corners.
        Section {
            Picker("Type de MP", selection: Binding(get: { model.segment }, set: { segment in
                model.chooseSegment(segment)
                Task { await model.searchForSegment() }
            })) {
                ForEach(MPSegment.allCases, id: \.self) { segment in
                    let unread = model.unreadCount(in: segment)
                    Text(unread > 0 ? "\(segment.title) (\(unread))" : segment.title).tag(segment)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 8, trailing: 4))
        }
    }
}
