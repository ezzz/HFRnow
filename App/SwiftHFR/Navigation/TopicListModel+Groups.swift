import HFRModels

/// What `TopicListModel.displayedGroups` is computed from (#1510).
struct TopicListGroupsKey: Equatable {
    let content: Int
    let hasContent: Bool
    let layout: FavoritesLayoutOptions?
    let collapsed: Set<String>
    let removed: [TopicSummary.ID: Int]
    let cleared: [TopicSummary.ID: Int]
}

/// The groups a topic list shows, and the screens that depend on them; apart so `TopicListModel.swift` stays under its length limit.
extension TopicListModel {
    /// The groups to show: the loaded ones, laid out by the favourites options when there are some. On flags and favourites
    /// a row marked « Lu » or whose flag was removed leaves the list (legacy `removeTopic`, `Favorites.swift:304-314` @ 87fe0d1c); a
    /// forum row stays, without its flag.
    /// Kept until one of its inputs changes (#1510): the list reads it at every build, a selection change included.
    var displayedGroups: [TopicGroup] {
        // Every input is read here, so the reader observes each of them, even when the kept groups are returned.
        let key = TopicListGroupsKey(
            content: loader.valueVersion, hasContent: loader.value != nil, layout: favorites?.layout,
            collapsed: favorites?.collapsedSections ?? [], removed: removedFlags, cleared: clearedRows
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
        // The page without the rows that left, before the layout: a category left empty goes as one HFR gave empty.
        if let favorites, let page = displayedFavoritesPage { return favorites.groups(for: page) }
        return content.groups.map { group in
            var group = group
            group.topics.removeAll { isTakenOut($0) }
            return group
        }
    }

    /// The row left the Favoris list since the last load: marked « Lu », or its flag removed. Never a forum row.
    func isTakenOut(_ topic: TopicSummary) -> Bool {
        source.isFavoritesList && (clearedRows[topic.id] != nil || removedFlags[topic.id] != nil)
    }

    /// The loaded favourites page without the rows that left the list; nil on a forum list and before the first load.
    var displayedFavoritesPage: FavoritesPage? {
        guard var page = loader.value?.favoritesPage else { return nil }
        guard !clearedRows.isEmpty || !removedFlags.isEmpty else { return page }
        for index in page.sections.indices { page.sections[index].topics.removeAll { isTakenOut($0) } }
        return page
    }

    /// No topic is left to show, whatever the options hide (« Aucun favori », « Aucun topic »).
    var hasNoTopic: Bool {
        if let page = displayedFavoritesPage { return page.sections.allSatisfy { $0.topics.isEmpty } }
        return loader.value?.isEmpty ?? true
    }

    /// The selection stays although the list writes none: the row of the open topic left the list (« Lu », « Supprimer ») and its
    /// reader stands beside it, as legacy, whose reader does not depend on the row (`Favorites.swift:933-937` @ 87fe0d1c). In a stack
    /// (`inStack`) none is the way back to the list.
    func keepsSelection(_ selected: TopicSummary?, over written: TopicSummary?, inStack: Bool) -> Bool {
        guard written == nil, !inStack, let selected else { return false }
        return isTakenOut(selected)
    }

    /// The page has topics but the options hide every section: the screen says so instead of looking empty.
    var allSectionsHidden: Bool {
        guard displayedFavoritesPage != nil, !hasNoTopic else { return false }
        return displayedGroups.isEmpty
    }
}
