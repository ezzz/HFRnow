/// What a list says about its own loading, failure and emptiness: legacy's in-line rows, inside the `List`, never a full-screen
/// state (#1309). Legacy @ 87fe0d1c: the red « Erreur : … » row (`MainWindow.swift:160-163`, `:711-714`; `Favorites.swift:682-686`;
/// `MPListView.swift:595-598`; `BookmarksPlusView.swift:180-183`; `AQPlusView.swift:392-395`), the grey « Aucune categorie » /
/// « Aucun topic » / « Aucun favori » / « Aucun message » / « Aucun bookmark » / « Aucune AQ » row (`MainWindow.swift:164-168`,
/// `:715-719`; `Favorites.swift:690-694`; `MPListView.swift:599-602`; `BookmarksPlusView.swift:185-188`; `AQPlusView.swift:397-400`)
/// and, on Alertes Qualitay alone, the centred « Chargement... » spinner row (`AQPlusView.swift:381-388`). The other lists have no
/// full-screen spinner and no spinner row.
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
    ///   - errorMessage: the failure's sentence. Alertes Qualitay and Bookmarks keep their items under it, as legacy does
    ///     (`AQPlusView.swift:286-293`); Catégories, the topic lists and Messages clear them (`ListStateRow.showsRows`).
    ///   - isLoading: a load is running.
    ///   - hasLoaded: a first load ended. A deliberate difference (#1309): legacy has no such flag and says « Aucune categorie » as
    ///     soon as nothing loads (`MainWindow.swift:164`); here a load that is suspended or cancelled leaves a blank list, and the empty
    ///     row does not flash before the first load ends.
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

    /// The same, for a list that fails with a `ListLoadError`. A load that starts clears the error row, as legacy clears
    /// `errorMessage` at the start of every load (`MainWindow.swift:27`, `:76`; `Favorites.swift:259`; `MPListView.swift:272`;
    /// `AQPlusView.swift:276`), though `ContentLoader` keeps the error until a load succeeds.
    static func rows(
        error: ListLoadError?, isLoading: Bool, hasLoaded: Bool, isEmpty: Bool, emptyText: String?, showsLoadingRow: Bool = false
    ) -> [ListStateRow] {
        rows(
            errorMessage: isLoading ? nil : error?.detail, isLoading: isLoading, hasLoaded: hasLoaded, isEmpty: isEmpty,
            emptyText: emptyText, showsLoadingRow: showsLoadingRow
        )
    }

    /// Legacy's `Text("Erreur : \(errorMessage)")`.
    static func errorText(_ message: String) -> String { "Erreur : \(message)" }
}

extension ListStateRow {
    /// Catégories, the topic lists and Messages draw their rows only while the last load did not fail: legacy empties the list when a
    /// load fails (`MainWindow.swift:33-34`, `:89-90`; `Favorites.swift:266-267`; `MPListView.swift:288-289`), so only the error row
    /// shows. `ContentLoader` keeps the old value after a failure; `loadFailed` is its error, kept until a load succeeds (so a retry
    /// does not bring the old rows back).
    static func showsRows(hasValue: Bool, loadFailed: Bool) -> Bool { hasValue && !loadFailed }
}
