import HFRModels

// Port of HFRswift/Swift/Favorites.swift (toggleSuperFavorite, `:944-956`; its menu entry, `:1150-1159`) @ 87fe0d1c. No difference: the
// super favourite is offered in Favoris only (the category lists, `MainWindow.swift:640-660`, and the search have none, #2053).
/// The flag state of a topic row (#869): the removal HFR confirmed and the super-favourite toggle of the Favoris lists.
extension TopicListModel {
    /// The last flag change HFR confirmed from this list since the last load (a removal is of any flag), nil when there was
    /// none.
    func confirmedFlagChange(_ topic: TopicSummary) -> ConfirmedFlagChange? {
        removedFlags[topic.id] == nil ? nil : .flagRemoved
    }

    /// The super-favourite toggle is offered: a Favoris list, an account whose super-favourites can be written, and a topic number.
    func canToggleSuperFavorite(_ topic: TopicSummary) -> Bool {
        favorites?.canMarkSuperFavorites == true && topic.topicID != nil
    }

    /// Adds or removes the row's super-favourite (`SuperFavoritesStore`, local, nothing sent to HFR; the store's add and remove are
    /// idempotent). A refused write leaves the row as it was; the list says it above its rows (`storeProblem`).
    func toggleSuperFavorite(_ topic: TopicSummary) async {
        guard let favorites, canToggleSuperFavorite(topic) else { return }
        await favorites.toggleSuperFavorite(topic)
    }
}

/// A flag change HFR confirmed on a row of the list.
enum ConfirmedFlagChange: Equatable {
    /// « Supprimer ».
    case flagRemoved
}
