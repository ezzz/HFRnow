import HFRModels

/// What `TopicListModel.displayedGroups` is computed from (#1510).
struct TopicListGroupsKey: Equatable {
    let content: Int
    let hasContent: Bool
    let layout: FavoritesLayoutOptions?
    let collapsed: Set<String>
    let supers: Set<TopicID>
    let removed: [TopicSummary.ID: Int]
    let added: [TopicSummary.ID: Int]
}

/// The groups a topic list shows, and the screens that depend on them; apart so `TopicListModel.swift` stays under its length limit.
extension TopicListModel {
    /// The groups to show: the loaded ones, laid out by the favourites options when there are some. On flags and favourites
    /// a row whose flag was removed leaves the list (legacy `removeTopic`); a forum row stays, without its flag.
    /// Kept until one of its inputs changes (#1510): the list reads it at every build, a selection change included.
    var displayedGroups: [TopicGroup] {
        // Every input is read here, so the reader observes each of them, even when the kept groups are returned.
        let key = TopicListGroupsKey(
            content: loader.valueVersion, hasContent: loader.value != nil, layout: favorites?.layout,
            collapsed: favorites?.collapsedSections ?? [], supers: favorites?.superFavorites ?? [],
            removed: removedFlags, added: addedFavorites
        )
        if let groupsMemo, groupsMemo.key == key { return groupsMemo.groups }
        let groups = groupsNow()
        groupsMemo = (key, groups)
        #if DEBUG
        groupings += 1
        #endif
        return groups
    }

    private func groupsNow() -> [TopicGroup] {
        guard let content = loader.value else { return [] }
        let groups: [TopicGroup]
        if let favorites, let page = content.favoritesPage { groups = favorites.groups(for: page) } else { groups = content.groups }
        // « Non lus » with nothing unread left (#1058): no row, so no empty header either, whatever the empty-sections setting says.
        if showsNoUnreadFavorites { return [] }
        guard source.isFavoritesList, !removedFlags.isEmpty else { return groups }
        return groups.map { group in
            var group = group
            // The later of a removal and an addition HFR confirmed decides (#869): a row added back stays.
            group.topics.removeAll { confirmedFlagChange($0) == .flagRemoved }
            if group.topics.isEmpty { group.isCollapsible = false }
            return group
        }
    }

    /// The page has topics but the options hide every section: the screen says so instead of looking empty.
    var allSectionsHidden: Bool {
        guard let content = loader.value, content.favoritesPage != nil, !content.isEmpty else { return false }
        return displayedGroups.isEmpty
    }

    /// A row of the favourites page is unread (`isUnread`) and still has its flag (#1058): « Non lus » can have something to show.
    var hasUnreadFavoriteRows: Bool {
        guard let page = loader.value?.favoritesPage else { return false }
        return page.sections.contains { section in
            section.topics.contains { FavoritesPresentation.isUnread($0) && confirmedFlagChange($0) != .flagRemoved }
        }
    }

    /// « Non lus » is on, the page has favourites and none is unread (#1058): the screen says so instead of listing nothing or
    /// empty headers. An unread row inside a folded section counts as unread, so this is false then.
    var showsNoUnreadFavorites: Bool {
        guard favorites?.unreadOnly == true, let content = loader.value else { return false }
        guard content.favoritesPage != nil, !content.isEmpty else { return false }
        return !hasUnreadFavoriteRows
    }
}
