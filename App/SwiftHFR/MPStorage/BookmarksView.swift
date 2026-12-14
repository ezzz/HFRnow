import HFRModels
import SwiftUI

// Port of HFRswift/Swift/BookmarksPlusView.swift (BookmarksPlusView) @ 87fe0d1c. Differences: the rows are the app's own
// (title, author, date, as legacy's `TopicListRowView` call); « Connectez-vous » when no account is current (legacy
// « MPStorage indisponible »); the error is LOT-130's sentence in the status colour. GAP-040. #1107: the list look of every list
// (`listLook`); the selected row keeps its accent background in both looks.
/// Plus › Bookmarks (LOT-132): the account's bookmarks, newest first. A row opens its message as the entry's reader, beside the
/// list on the regular-width iPad (#1089) or pushed on the Plus stack (`PlusStackReader`); a swipe deletes it.
struct BookmarksView: View {
    @State private var model: BookmarksModel
    let environment: AppEnvironment
    /// The row « Page numéro… » asks about (#1710; legacy opens the picker on 1…1 for a bookmark).
    @State private var pagePrompt: TopicSummary?
    @Environment(\.listDensity) private var density
    @Environment(\.openTopicInDetail) private var openInDetail
    @Environment(AccountsModel.self) private var accounts: AccountsModel?

    init(mpStorage: MPStorageSyncModel?, selection: BookmarkSelection, environment: AppEnvironment) {
        _model = State(initialValue: BookmarksModel(mpStorage: mpStorage, selection: selection))
        self.environment = environment
    }

    var body: some View {
        List {
            // #1107: every row of the list takes its look, once for the whole content.
            Group {
                switch model.state {
                case .signedOut:
                    EmptyView()
                case .notSyncing:
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Stockage MP désactivé", systemImage: "tray").scaledFont(.headline)
                        Text("Active « Activer le stockage MP » dans Réglages pour récupérer tes bookmarks.")
                            .scaledFont(.footnote).foregroundStyle(.secondary)
                    }
                case .syncing:
                    listContent
                }
            }
            .listLookRows()
        }
        .listLook()
        .overlay { placeholder }
        .modifier(TopicPagePrompt(topic: $pagePrompt, open: openPromptedPage))
        .navigationTitle("Bookmarks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.state == .syncing {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await UserRefresh.run { await model.refreshSucceeded() } }
                    } label: {
                        Label { Text("Actualiser") } icon: { ToolbarRefreshIcon(isLoading: model.isRefreshing) }
                    }
                    .disabled(model.isRefreshing)
                }
            }
        }
        // Legacy's system pull, top only (`BookmarksPlusView.swift:233` @ 87fe0d1c), with its completion haptic (`:106`).
        .refreshable { await UserRefresh.run(startsWithHaptic: false) { await model.refreshSucceeded() } }
        .task { await model.load() }
    }

    /// What stands in for the rows: the sign-in prompt, or the empty list (the shared states, #1553).
    @ViewBuilder private var placeholder: some View {
        if let prompt = model.signInPrompt(current: accounts?.current) {
            SignInPromptView(prompt: prompt, refresh: model.refresh)
        } else if model.state == .syncing, model.bookmarks.isEmpty {
            EmptyStateView(title: "Aucun bookmark", symbol: "bookmark", refresh: model.refresh)
        }
    }

    @ViewBuilder
    private var listContent: some View {
        if let error = model.errorMessage {
            StatusLabel(text: "Erreur : \(error)", symbol: "exclamationmark.triangle.fill", tint: .accessibleError)
        }
        let bookmarks = model.bookmarks
        if !bookmarks.isEmpty {
            ForEach(Array(bookmarks.enumerated()), id: \.element.id) { index, bookmark in
                Button { open(bookmark) } label: { BookmarkRow(bookmark: bookmark) }
                    .buttonStyle(.plain)
                    // The quick actions of every topic row (#1710, legacy `.generic`, `TopicQuickActions.menu`).
                    .contextMenu { rowMenu(bookmark).menuItemsInLabelColor() }
                    // On the button, not in its label: a list ignores `listRowInsets` set inside a button's label.
                    .listRowInsets(density.rowInsets)
                    // #842 (a theme's `surface` or `selection`), #1107 (the dense look's clear row), #1073 (the light selection tint),
                    // the table theme's alternate rows as the other lists.
                    .listLookRow(isSelected: isSelected(bookmark), isAlternate: index.isMultiple(of: 2) == false)
                    .accessibilityAddTraits(isSelected(bookmark) ? .isSelected : [])
            }
            .onDelete { offsets in
                let removed = offsets.map { bookmarks[$0] }
                Task {
                    for bookmark in removed {
                        let wasOpen = await model.delete(bookmark)
                        // Legacy clears the detail column when the bookmark it shows is deleted (`MainWindow.swift:2266-2271`).
                        if wasOpen { openInDetail?.close() }
                    }
                }
            }
        }
    }

    /// The shared quick-action menu; the entries that open a page need the detail column (hidden without it, #1162).
    private func rowMenu(_ bookmark: MPStorageBookmark) -> some View {
        let open: ((TopicSummary, TopicOpening) -> Void)? = openInDetail.map { opener in
            { _, opening in
                model.didOpen(bookmark)
                opener(opening.target, title: BookmarkList.title(of: bookmark))
            }
        }
        return TopicRowMenu(topic: BookmarkList.summary(of: bookmark), context: .plusList, open: open, askPage: { pagePrompt = $0 })
    }

    /// Opens the page the page prompt named, as the entry's reader: the row is found again by its link.
    private func openPromptedPage(_ topic: TopicSummary, _ opening: TopicOpening) {
        guard let bookmark = model.bookmarks.first(where: { BookmarkList.summary(of: $0).path == topic.path }) else { return }
        model.didOpen(bookmark)
        openInDetail?(opening.target, title: BookmarkList.title(of: bookmark))
    }

    /// Selected only while it shows beside the list.
    private func isSelected(_ bookmark: MPStorageBookmark) -> Bool {
        openInDetail?.besideTheList == true && model.selectedID == bookmark.id
    }

    private func open(_ bookmark: MPStorageBookmark) {
        guard let target = BookmarkList.target(of: bookmark) else { return }
        model.didOpen(bookmark)
        openInDetail?(target, title: BookmarkList.title(of: bookmark))
    }
}

/// One bookmark: its title, the author on the left and the date on the right (`BookmarksPlusView.swift:191-203`).
struct BookmarkRow: View {
    let bookmark: MPStorageBookmark

    var body: some View {
        // The shared title + info line row (#1551): the density, the stacking at accessibility sizes and the theme's text, which
        // this row did not follow before.
        TitledInfoRow(
            title: BookmarkList.title(of: bookmark), titleStyle: AnyShapeStyle(.primary),
            info: RowInfo(leading: bookmark.author, trailing: BookmarkList.dateText(of: bookmark))
        )
        .accessibilityElement(children: .combine)
    }
}
