import HFRModels

// Port of HFRswift/Swift/Favorites.swift (markTopicAsRead, removeFavoriteFlag, `:841-886`) and HFRswift/Swift/MainWindow.swift
// (markTopicAsRead, removeFlag, `:536-570`) @ 2440d79. Differences: GAP-029, GAP-034, GAP-035; "Lu" is local on a forum list and
// also reads the topic's last page on the flags and favourites lists, as legacy (`Favorites.swift:924-942` @ 87fe0d1c, #675); it
// lasts until a load that starts after it, and is offered only on a row drawn bold (a forum row's marker, a flags or favourites
// row's flag link, `LegacyTopicRowView.isBold`, #1685, #1711); opening a row marks it too;
// "Supprimer" goes through LOT-051 and a row leaves the list only on HFR's confirmation.
/// The row actions of a topic list (LOT-125): the leading "Lu" and trailing "Supprimer" swipes, also in the row's menu and
/// as VoiceOver actions. Legacy offers « Supprimer » on every favourites row and on a forum row that has a flag, « Lu » on every
/// favourites row; here « Lu » is offered where the row shows something to clear (`canMarkRead`).
extension TopicListModel {
    /// The row has a flag the user can act on: every row of flags and favourites, a forum row with a flag colour or a flag
    /// link (legacy `topicHasFlag`, `MainWindow.swift:444-449` @ 2440d79), until its flag is removed.
    func hasFlag(_ topic: TopicSummary) -> Bool {
        if confirmedFlagChange(topic) != nil { return false }
        return source.isFavoritesList || loadedFilter != .all || topic.flag != nil || topic.flagPath != nil
    }

    /// The user marked the row "Lu" or opened it since the last load.
    func isMarkedRead(_ topic: TopicSummary) -> Bool { markedRead[topic.id] != nil }

    /// The row shows as read: HFR said so, or the user marked it "Lu" (or opened it) since the last load.
    func isRead(_ topic: TopicSummary) -> Bool { topic.readState != .unread || isMarkedRead(topic) }

    /// "Lu" is offered on a flagged row the list shows unread, until the user marked it. A forum row is unread by its `sujetCase1`
    /// marker (LOT-022). The flags and favourites rows are `.unknown` (LOT-024) and carry no marker: they show unread by the bold weight
    /// (`LegacyTopicRowView.isBold`, the flag link, `Favorite.m:163-172`) and the pages-behind capsule, as legacy's Favoris rows (« Lu »
    /// on the row, `Favorites.swift:1143-1150`, `:1189-1197` @ 87fe0d1c), so « Lu » clears both (#1685, #1711).
    func canMarkRead(_ topic: TopicSummary) -> Bool {
        guard hasFlag(topic), !isMarkedRead(topic) else { return false }
        switch topic.readState {
        case .unread: return true
        case .unknown: return source.isFavoritesList && LegacyTopicRowView.isBold(topic, markedRead: false)
        case .read: return false
        }
    }

    /// "Lu": the row shows as read until a later load. On the flags and favourites lists it also marks the topic read on the forum,
    /// with one GET whose answer is ignored (legacy `Favorites.swift` `markTopicAsRead`, #675); on a forum list nothing is sent (legacy
    /// `MainWindow.swift:605`, GAP-034). Returns that request, for the tests to wait on.
    @discardableResult
    func markRead(_ topic: TopicSummary) -> Task<Void, Never>? {
        guard canMarkRead(topic) else { return nil }
        rowActionSerial += 1
        markedRead[topic.id] = rowActionSerial
        guard source.isFavoritesList, let flagActions else { return nil }
        return Task { await flagActions.markRead(topic) }
    }

    /// The user opened the row's topic: it reads as visited until a later load, as « Lu » does (legacy `isLocallyViewedInApp`, set when
    /// the row is opened, `Favorites.swift:1181-1188`; `MainWindow.swift:745-751` @ 87fe0d1c). Only a row drawn unread is marked, so
    /// opening a row that has nothing to clear changes nothing (#1711).
    func markOpened(_ topic: TopicSummary) {
        guard LegacyTopicRowView.isBold(topic, markedRead: isMarkedRead(topic)) else { return }
        rowActionSerial += 1
        markedRead[topic.id] = rowActionSerial
    }

    /// "Supprimer" is offered: logged in, a flag to remove and a topic number to name.
    func canRemoveFlag(_ topic: TopicSummary) -> Bool {
        flagActions != nil && topic.topicID != nil && hasFlag(topic)
    }

    /// The removal of the row's flag is in flight ("Suppression…", disabled).
    func isRemovingFlag(_ topic: TopicSummary) -> Bool { removingFlags.contains(topic.id) }

    /// The context menu lists "Supprimer" only while it can run: HIG hides what is unavailable instead of dimming it (#1162). The
    /// trailing swipe button keeps its disabled "Suppression…" state.
    func menuOffersRemove(_ topic: TopicSummary) -> Bool { canRemoveFlag(topic) && !isRemovingFlag(topic) }

    /// The context menu lists "Filtrer les posts" on a row of either Favoris mode (« Drapeaux & Favoris » and « Favoris uniquement »:
    /// legacy `Favorites.swift:412-434` @ 87fe0d1c gives `onFilterPosts` to every row, #1709) with a topic number, and only while
    /// no filter run is busy (#1162).
    func menuOffersFilter(_ topic: TopicSummary, filterIsBusy: Bool) -> Bool {
        source.isFavoritesList && topic.topicID != nil && !filterIsBusy
    }

    /// "Supprimer": removes the row's flag (legacy `removeFavoriteFlag`, the favourites list POST). On HFR's confirmation the
    /// row leaves the flags and favourites lists, and a forum row loses its flag; otherwise the row stays and
    /// `actionFailure` says why. A removal in flight is not sent a second time, and an unconfirmed one is never resent.
    func removeFlag(_ topic: TopicSummary) async {
        guard let flagActions, let topicID = topic.topicID, hasFlag(topic), !removingFlags.contains(topic.id) else { return }
        removingFlags.insert(topic.id)
        defer { removingFlags.remove(topic.id) }
        switch await flagActions.removeFavorite(topicID) {
        case .done:
            rowActionSerial += 1
            removedFlags[topic.id] = rowActionSerial
        case .failed(let reason):
            fail(.flagRemoval, reason)
        case .retryable(let reason):
            fail(.flagRemoval, reason)
            retryableRemoval = topic
        }
    }

    /// Shows `reason` as the failure of `kind`; the « Réessayer » of another action is dropped (#869 review).
    func fail(_ kind: RowActionFailure, _ reason: String) {
        if kind != .flagRemoval { retryableRemoval = nil }
        actionFailureKind = kind
        actionFailure = reason
    }

    /// Hides the failure once read.
    func clearActionFailure() {
        actionFailure = nil
        retryableRemoval = nil
    }
}
