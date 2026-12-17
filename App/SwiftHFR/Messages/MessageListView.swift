import HFRModels
import HFRStorage
import SwiftUI

// Port of HFRswift/Swift/MPListView.swift (MPListView) @ 2440d79. Differences: logged out, the sign-in prompt of
// `MPListView.swift:588` @ 87fe0d1c (#1317, GAP-037), « Se reconnecter » with a current account;
// paged (legacy shows page 1 only); the conversation opens
// in the reader column (GAP-110); the Tous / MP / MP multiples switch is new (LOT-171, #899), its last position remembered per account.
// LOT-185: the pager (legacy shows page 1 only, no counterpart) is the system bottom bar (`PagerToolbar`); GAP-221.
// #1013: the switch is a row of the list under the large title, so it scrolls away with it.
// #1309: « Actualiser » is legacy's toolbar button (`MPListView.swift:668-676` @ 87fe0d1c, `ToolbarRefreshButton`) beside the system
// pull (`MPListView.swift:625`, #1904); on the iPhone Duo cover screen it is at the bottom of the toolbar column, as legacy
// (`refreshToolbarPlacement`, GAP-713).
// #1309: failure and empty are legacy's rows of the list (`MPListView.swift:595-602`, `ListStateRow`), no full-screen state.
/// The Messages list: the member's conversations, paged, with the system pull to refresh. A tap selects a row; the reader shows it.
/// "Nouveau message" opens the new-MP composer (LOT-128) when an account is current and the page links to the form.
struct MessageListView: View {
    let model: MessageListModel
    /// The current account's composer; nil when logged out, which hides "Nouveau message".
    let composer: ComposerServices?
    @State private var newMessage: ReplyComposerModel?
    @State private var titleVisibility = TitleVisibility()
    /// The row whose page prompt is shown.
    @State private var pagePrompt: TopicSummary?
    /// What the rows' menus do that this list owns (#1510).
    @State private var rowActions = TopicListRowActions()
    /// The time the rows' relative dates are told against, besides the load's own (`RelativeDateClock`, #1510).
    @State private var labelsNow = Date.distantPast
    @Environment(AccountsModel.self) private var accounts: AccountsModel?
    @Environment(\.phoneDisplayKind) private var phoneDisplayKind

    var body: some View {
        let loader = model.loader
        // Built here, not in the rows' lazy builders (#1510): the rows' builds read no model property, so a model change reaches
        // them through their values only.
        let actions = updatedRowActions()
        let now = max(loader.loadedAt, labelsNow)
        let rows = !model.showsRows ? [] : model.visibleThreads.map { thread in
            MessageListRow(
                thread: thread, isUnread: model.isUnread(thread), flagLabel: model.flagLabel(for: thread),
                isSelected: model.selected == thread, now: now, model: model,
                actions: actions
            )
        }
        List(selection: Binding(get: { model.selected }, set: { model.selected = $0 })) {
            // #1107: every row of the list takes its look, once for the whole content.
            Group {
                ScreenLargeTitle(title: "Messages", visibility: titleVisibility)
                // A row of the list under the large title, like the category list's filter: it scrolls away with the content (#1013).
                if model.showsSegmentSwitch { MessageSegmentSwitch(model: model) }
                ForEach(model.stateRows) { ListStateRowView(row: $0) }
                if model.showsRows {
                    ForEach(rows, id: \.thread.id) { row in
                        // The row background outside the equatable row, beside the tag: set inside it, the selection
                        // highlight was lost on a later layout pass (#1572).
                        // The density's insets too, for the same reason (#1677).
                        row.equatable().listLookRow(isSelected: row.isSelected)
                            .densityRowInsets()
                            .reselectOnTap(row.thread, in: Binding(get: { model.selected }, set: { model.selected = $0 }))
                            .tag(row.thread)
                    }
                }
            }
            .listLookRows()
        }
        .listLook() // explicit: the automatic style is a plain list in an iPad column (#1073)
        .listScreenHead(title: "Messages", style: .largeThenInline, visibility: titleVisibility) { overlay(loader) }
        .listScreenFooter(confirmation: model.sentConfirmation, closeConfirmation: model.clearSentConfirmation)
        .pagerBar((model.showsRows ? loader.value : nil).map { $0.page > 1 || $0.hasNext } == true ? model.pager : nil)
        .toolbar {
            ToolbarItem(placement: phoneDisplayKind.refreshToolbarPlacement) {
                ToolbarRefreshButton(isLoading: model.isRefreshing, usesPrimaryStyle: model.refreshUsesPrimaryStyle) {
                    Task { await model.refreshFromToolbar() }
                }
            }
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
        .sheet(item: $newMessage) { composer in
            ReplyComposerView(model: composer) { reason in
                Task { await model.newMessageDidClose(reason, subject: composer.subject) }
            }
        }
        .modifier(TopicPagePrompt(topic: $pagePrompt) { topic, opening in
            // The prompt's row is a summary: its conversation is the one the page lists.
            if let thread = loader.value?.threads.first(where: { $0.summary.id == topic.id }) { model.open(thread, at: opening) }
        })
        // Legacy's system pull, top only (`MPListView.swift:625` @ 87fe0d1c), with its completion haptic (`:297`).
        .refreshable { await UserRefresh.run(model.loader, startsWithHaptic: false) { await model.refresh() } }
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

    /// Hands the rows' menus this list's page prompt (the page prompt opens on the row's current page). Not observed: the menus
    /// read it when they open.
    private func updatedRowActions() -> TopicListRowActions {
        rowActions.askPage = { [pagePrompt = $pagePrompt] in pagePrompt.wrappedValue = $0 }
        return rowActions
    }

    @ViewBuilder
    private func overlay(_ loader: ContentLoader<MessageListContent>) -> some View {
        if model.showsRows {
            if model.isSearchingSegment, model.visibleThreads.isEmpty {
                ProgressView("Recherche dans « \(model.segment.title) »")
            } else if model.visibleThreads.isEmpty, let prompt = model.signInPrompt(current: accounts?.current) {
                // Logged out: legacy's prompt (`MPListView.swift:580-593` @ 87fe0d1c), not a row.
                SignInPromptView(prompt: prompt, refresh: model.refresh)
            }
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
    /// The time the row's relative date is told against (`TopicListRowState.now`).
    let now: Date
    let model: MessageListModel
    let actions: TopicListRowActions

    var body: some View {
        MessageRowView(thread: thread, isUnread: isUnread, flagLabel: flagLabel, now: now)
            // At the call site, not inside the row: the pill is the list's highlight, the row stays measurable alone (#803).
            .rowPill(MessageRowView.rowTint(isUnread: isUnread))
            // The legacy quick actions, then (#676) "Marquer non lu" and "Supprimer" after a divider.
            .contextMenu {
                TopicRowMenu(topic: thread.summary, context: .privateMessages, open: { _, opening in
                    model.open(thread, at: opening)
                }, askPage: { [actions] topic in actions.askPage(topic) })
                .menuItemsInLabelColor()
            }
    }
}

/// Equal inputs draw the same row.
extension MessageListRow: Equatable {
    nonisolated static func == (lhs: MessageListRow, rhs: MessageListRow) -> Bool {
        lhs.thread == rhs.thread && lhs.isUnread == rhs.isUnread && lhs.flagLabel == rhs.flagLabel && lhs.isSelected == rhs.isSelected
            && lhs.now == rhs.now && lhs.model === rhs.model && lhs.actions === rhs.actions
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
