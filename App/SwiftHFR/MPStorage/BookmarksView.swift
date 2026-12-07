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
    @Environment(\.listDensity) private var density
    @Environment(\.openTopicInDetail) private var openInDetail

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
                    Text("Connecte-toi pour voir tes bookmarks.").foregroundStyle(.secondary)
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
        .navigationTitle("Bookmarks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.state == .syncing {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await model.refresh() }
                    } label: {
                        Label { Text("Actualiser") } icon: { ToolbarRefreshIcon(isLoading: model.isRefreshing) }
                    }
                    .disabled(model.isRefreshing)
                }
            }
        }
        .refreshable { await model.refresh() }
        .task { await model.load() }
    }

    @ViewBuilder
    private var listContent: some View {
        if let error = model.errorMessage {
            StatusLabel(text: "Erreur : \(error)", symbol: "exclamationmark.triangle.fill", tint: .accessibleError)
        }
        let bookmarks = model.bookmarks
        if bookmarks.isEmpty {
            Text("Aucun bookmark").foregroundStyle(.secondary)
        } else {
            ForEach(bookmarks) { bookmark in
                Button { open(bookmark) } label: { BookmarkRow(bookmark: bookmark) }
                    // On the button, not in its label: a list ignores `listRowInsets` set inside a button's label.
                    .listRowInsets(density.rowInsets)
                    // #842 (a theme's `surface` or `selection`), #1107 (the dense look's clear row), #1073 (the light selection tint).
                    .listLookRow(isSelected: isSelected(bookmark))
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
