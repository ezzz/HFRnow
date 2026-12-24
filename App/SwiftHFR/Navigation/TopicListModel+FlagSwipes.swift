import HFRModels

// Port of HFRswift/Swift/Favorites.swift (trailing swipe « Supprimer », `:1198-1211`; super-favourite menu entry, `:1150-1158`) and
// HFRswift/Swift/MainWindow.swift (trailing swipe « Supprimer », `:761-770`) @ 87fe0d1c. Differences (#869, operator decisions of
// 2026-11-13 and 2026-11-28, M4): the removal is named by the row's state (« Retirer des favoris » on a favourite, legacy
// « Supprimer » on another flag); the super favourite is in the menu and the VoiceOver actions of every list, not the swipe (as
// legacy, #1691). No « Ajouter aux favoris » from a list, as legacy (removed by #1944).
/// The flag actions of a topic row (#869): the removal named by the row's state and the super-favourite toggle (menu and
/// VoiceOver, #1691).
extension TopicListModel {
    /// The last flag change HFR confirmed from this list since the last load (a removal is of any flag), nil when there was
    /// none.
    func confirmedFlagChange(_ topic: TopicSummary) -> ConfirmedFlagChange? {
        removedFlags[topic.id] == nil ? nil : .flagRemoved
    }

    /// The row is in the account's favourites: HFR's `favoris.gif` (`TopicFlag.yellow`), or a list that only holds favourites
    /// (Favoris, the Favoris filter of a category), until HFR confirmed its removal.
    func isFavorite(_ topic: TopicSummary) -> Bool {
        if confirmedFlagChange(topic) != nil { return false }
        return topic.flag == .yellow || source == .favorites || (source.isForumList && loadedFilter == .favorites)
    }

    /// The name of the flag removal on this row: « Retirer des favoris » on a favourite, legacy « Supprimer » on another flag
    /// (the same `manageaction.php` POST, `TopicFlagFlow.removeFavoriteFromList`).
    func removeFlagTitle(_ topic: TopicSummary) -> String {
        TopicRowFlagState(isFavorite: isFavorite(topic)).removeTitle
    }

    /// The super-favourite toggle is offered: an account whose super-favourites can be written, and a topic number.
    func canToggleSuperFavorite(_ topic: TopicSummary) -> Bool {
        superFavoriteOptions?.canMarkSuperFavorites == true && topic.topicID != nil
    }

    /// The row is a super-favourite of the current account (the menu and VoiceOver label; the row's tint stays `isSuperFavorite`).
    func isMarkedSuperFavorite(_ topic: TopicSummary) -> Bool {
        guard let superFavoriteOptions else { return false }
        return FavoritesPresentation.isSuper(topic, in: superFavoriteOptions.superFavorites)
    }

    /// The super-favourite label that follows the row's state.
    func superFavoriteTitle(_ topic: TopicSummary) -> String {
        TopicRowFlagState(isMarkedSuper: isMarkedSuperFavorite(topic)).superTitle
    }

    /// The title of the row-action alert: what failed (HIG › Alerts, #1175).
    var actionFailureTitle: String {
        switch actionFailureKind {
        case .flagRemoval: AlertTitles.flagRemoveFailed
        case .superFavoriteSave: AlertTitles.superFavoriteSaveFailed
        }
    }

    /// Adds or removes the row's super-favourite (`SuperFavoritesStore`, local, nothing sent to HFR; the store's add and remove are
    /// idempotent). A refused write leaves the row as it was; a forum list says why in its alert (the favourites lists show
    /// `storeProblem` above the rows already).
    func toggleSuperFavorite(_ topic: TopicSummary) async {
        guard let superFavoriteOptions, canToggleSuperFavorite(topic) else { return }
        if await !superFavoriteOptions.toggleSuperFavorite(topic), favorites == nil {
            fail(.superFavoriteSave, FavoritesOptionsModel.superWriteFailure)
        }
    }
}

/// A flag change HFR confirmed on a row of the list.
enum ConfirmedFlagChange: Equatable {
    /// « Supprimer » / « Retirer des favoris ».
    case flagRemoved
}

/// Which row action an alert of the topic list is about.
enum RowActionFailure: Equatable {
    /// « Supprimer » / « Retirer des favoris ».
    case flagRemoval
    /// « Ajouter aux / Retirer des super favoris ».
    case superFavoriteSave
}
