import SwiftUI

/// What a list says about its own loading, failure and emptiness: legacy's in-line rows, inside the `List`, never a full-screen
/// state (#1309). Legacy @ 87fe0d1c: the red « Erreur : … » row (`MainWindow.swift:160-163`, `:711-714`; `Favorites.swift:682-686`;
/// `MPListView.swift:595-598`; `BookmarksPlusView.swift:180-183`; `AQPlusView.swift:392-395`), the grey « Aucune categorie » /
/// « Aucun topic » / « Aucun favori » / « Aucun message » / « Aucun bookmark » / « Aucune AQ » row (`MainWindow.swift:164-168`,
/// `:715-719`; `Favorites.swift:690-694`; `MPListView.swift:599-602`; `BookmarksPlusView.swift:185-188`; `AQPlusView.swift:397-400`)
/// and, on Alertes Qualitay alone, the centred « Chargement... » spinner row (`AQPlusView.swift:381-388`). The other lists have no
/// spinner but the toolbar icon (`ToolbarRefreshIcon`).
enum ListStateRow: Equatable, Identifiable {
    /// « Chargement... » with a spinner, centred (Alertes Qualitay).
    case loading
    /// « Erreur : » and the failure's sentence, red.
    case error(String)
    /// What is missing, grey.
    case empty(String)

    var id: String {
        switch self {
        case .loading: "loading"
        case .error: "error"
        case .empty: "empty"
        }
    }

    /// The rows a list shows above its own rows, in legacy's order (loading, error, empty).
    ///
    /// - Parameters:
    ///   - errorMessage: the failure's sentence; the row shows whatever the list kept (legacy shows it over rows too).
    ///   - isLoading: a load is running.
    ///   - hasLoaded: a first load ended. Legacy has no such flag; without it the empty row would flash before the first load.
    ///   - isEmpty: the list shows no row of its own.
    ///   - emptyText: the empty row's text; nil when another state owns the empty list (the sign-in prompt, « Toutes les sections
    ///     sont repliées »).
    ///   - showsLoadingRow: the list draws legacy's spinner row (Alertes Qualitay only).
    ///   - emptyBesideError: the empty row shows next to the error (Bookmarks: legacy tests `bookmarks.isEmpty` alone,
    ///     `BookmarksPlusView.swift:185`; every other list also needs no error and no running load).
    static func rows(
        errorMessage: String?, isLoading: Bool, hasLoaded: Bool, isEmpty: Bool, emptyText: String?,
        showsLoadingRow: Bool = false, emptyBesideError: Bool = false
    ) -> [ListStateRow] {
        var rows: [ListStateRow] = []
        if showsLoadingRow, isLoading, isEmpty { rows.append(.loading) }
        if let errorMessage { rows.append(.error(Self.errorText(errorMessage))) }
        if let emptyText, hasLoaded, isEmpty, emptyBesideError || (!isLoading && errorMessage == nil) {
            rows.append(.empty(emptyText))
        }
        return rows
    }

    /// The same, for a list that fails with a `ListLoadError`.
    static func rows(
        error: ListLoadError?, isLoading: Bool, hasLoaded: Bool, isEmpty: Bool, emptyText: String?, showsLoadingRow: Bool = false
    ) -> [ListStateRow] {
        rows(
            errorMessage: error?.detail, isLoading: isLoading, hasLoaded: hasLoaded, isEmpty: isEmpty, emptyText: emptyText,
            showsLoadingRow: showsLoadingRow
        )
    }

    /// Legacy's `Text("Erreur : \(errorMessage)")`.
    static func errorText(_ message: String) -> String { "Erreur : \(message)" }
}

/// One in-line state row: a `Text` in the list's own body font, red or secondary as legacy's.
struct ListStateRowView: View {
    let row: ListStateRow

    var body: some View {
        switch row {
        case .loading:
            // `AQPlusView.swift:381-388` @ 87fe0d1c: `HStack { Spacer(); ProgressView("Chargement..."); Spacer() }`.
            HStack {
                Spacer()
                ProgressView("Chargement...")
                Spacer()
            }
        case .error(let text):
            Text(text).foregroundStyle(.red)
        case .empty(let text):
            Text(text).foregroundStyle(.secondary)
        }
    }
}

extension ForumListModel {
    /// Catégories' rows: `MainWindow.swift:160-169` @ 87fe0d1c.
    var stateRows: [ListStateRow] {
        ListStateRow.rows(
            error: loader.error, isLoading: loader.isLoading, hasLoaded: loader.value != nil,
            isEmpty: loader.value?.sections.isEmpty ?? true, emptyText: "Aucune categorie"
        )
    }
}

extension TopicListModel {
    /// The topic lists' rows: « Aucun topic » (`MainWindow.swift:711-719`), « Aucun favori » on Favoris and Drapeaux
    /// (`Favorites.swift:682-694`). The page holds no topic at all: a page whose topics the options hide is the options' own
    /// state (`NoUnreadTopicsView`, `AllSectionsCollapsedView`, legacy `allSectionsCollapsedState`, `Favorites.swift:617`), and
    /// logged out Favoris is legacy's sign-in prompt.
    var stateRows: [ListStateRow] {
        ListStateRow.rows(
            error: loader.error, isLoading: loader.isLoading, hasLoaded: loader.value != nil,
            isEmpty: loader.value?.isEmpty ?? true,
            emptyText: signInPrompt(current: nil) == nil ? (source.isFavoritesList ? "Aucun favori" : "Aucun topic") : nil
        )
    }
}

extension MessageListModel {
    /// The Messages list's rows: « Aucun message » (`MPListView.swift:595-602` @ 87fe0d1c), none while the segment search runs or
    /// logged out (legacy's prompt, `:588`).
    var stateRows: [ListStateRow] {
        ListStateRow.rows(
            error: loader.error, isLoading: loader.isLoading || isSearchingSegment, hasLoaded: loader.value != nil,
            isEmpty: visibleThreads.isEmpty, emptyText: signInPrompt(current: nil) == nil ? "Aucun message" : nil
        )
    }
}

extension BookmarksModel {
    /// Bookmarks' rows: the error and « Aucun bookmark » (`BookmarksPlusView.swift:180-188` @ 87fe0d1c). Legacy shows the empty
    /// row whenever the list is empty, a failed call included.
    var stateRows: [ListStateRow] {
        ListStateRow.rows(
            errorMessage: errorMessage, isLoading: false, hasLoaded: true, isEmpty: bookmarks.isEmpty, emptyText: "Aucun bookmark",
            emptyBesideError: true
        )
    }
}

extension QualityAlertsModel {
    /// Alertes Qualitay's rows: « Chargement... », the error, « Aucune AQ » (`AQPlusView.swift:381-400` @ 87fe0d1c).
    var stateRows: [ListStateRow] {
        ListStateRow.rows(
            error: failure, isLoading: isLoading, hasLoaded: hasLoaded, isEmpty: rows.isEmpty, emptyText: "Aucune AQ",
            showsLoadingRow: true
        )
    }
}
