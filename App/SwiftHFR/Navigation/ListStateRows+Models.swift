import Foundation

extension ForumListModel {
    /// The categories are drawn unless the last load failed (`ListStateRow.showsRows`).
    var showsRows: Bool { ListStateRow.showsRows(hasValue: loader.value != nil, loadFailed: loader.error != nil) }

    /// Catégories' rows: `MainWindow.swift:160-169` @ 87fe0d1c.
    var stateRows: [ListStateRow] {
        ListStateRow.rows(
            error: loader.error, isLoading: loader.isLoading, hasLoaded: loader.value != nil,
            isEmpty: loader.value?.sections.isEmpty ?? true, emptyText: "Aucune categorie"
        )
    }
}

extension TopicListModel {
    /// The topics are drawn unless the last load failed (`ListStateRow.showsRows`).
    var showsRows: Bool { ListStateRow.showsRows(hasValue: loader.value != nil, loadFailed: loader.error != nil) }

    /// HFR's own message on a logged-in Favoris or Drapeaux page (a `.hop` notice): legacy throws it as the load's error, so the
    /// list shows « Erreur : <message> » (`ObjCFavoritesLoaderWorker.m:65`, `:83-89` @ 87fe0d1c). A category list ignores its notice
    /// (`ObjCForumTopicsLoaderWorker.m:163-174`).
    /// A current account whose session lapsed gets the same row: legacy shows its prompt with no current account only
    /// (`Favorites.swift:476-478`, #1952).
    private var favoritesNoticeError: String? {
        guard source.isFavoritesList else { return nil }
        let notice: String? = switch loader.value?.emptyReason {
        case .notice(let text): text
        case .signInRequired(let text): text
        case .nothing, nil: nil
        }
        // No notice is a real list page without a topic (`FavoritesParser`): legacy throws only on a page whose body has no id
        // (`:80-89`), so that one stays « Aucun favori ». A `.hop` without text is legacy's fallback sentence.
        return notice.map { $0.isEmpty ? "Authentification requise" : $0 }
    }

    /// The topic lists' rows: « Aucun topic » (`MainWindow.swift:711-719`), « Aucun favori » on Favoris and Drapeaux
    /// (`Favorites.swift:682-694`). The page holds no topic at all: a page whose topics the options hide is the options' own
    /// state (`AllSectionsCollapsedView`, legacy `allSectionsCollapsedState`, `Favorites.swift:617`), and
    /// logged out Favoris is legacy's sign-in prompt, alone: no error row beside it (`Favorites.swift:666-681`).
    func stateRows(current: AccountRow?, accountsAreRead: Bool = true) -> [ListStateRow] {
        guard signInPrompt(current: current, accountsAreRead: accountsAreRead) == nil else { return [] }
        return ListStateRow.rows(
            errorMessage: loader.isLoading ? nil : (loader.error?.detail ?? favoritesNoticeError),
            isLoading: loader.isLoading, hasLoaded: loader.value != nil, isEmpty: loader.value?.isEmpty ?? true,
            emptyText: source.isFavoritesList ? "Aucun favori" : "Aucun topic"
        )
    }

    /// The rows for the app's accounts (see `signInPrompt(accounts:)`).
    func stateRows(accounts: AccountsModel?) -> [ListStateRow] {
        stateRows(current: accounts?.current, accountsAreRead: accounts?.hasRestored ?? false)
    }
}

extension MessageListModel {
    /// The conversations are drawn unless the last load failed (`ListStateRow.showsRows`).
    var showsRows: Bool { ListStateRow.showsRows(hasValue: loader.value != nil, loadFailed: loader.error != nil) }

    /// The Messages list's rows: « Aucun message » (`MPListView.swift:595-602` @ 87fe0d1c), none without a `current` account
    /// (legacy's prompt, `:588`).
    func stateRows(current: AccountRow?) -> [ListStateRow] {
        ListStateRow.rows(
            error: loader.error, isLoading: loader.isLoading, hasLoaded: loader.value != nil,
            isEmpty: visibleThreads.isEmpty, emptyText: signInPrompt(current: current) == nil ? "Aucun message" : nil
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
