import HFRModels

/// How the favourites list is laid out, from the legacy settings (`sujets_avec_cat`, `FavoritesShowCollapsedSections`).
struct FavoritesLayoutOptions: Equatable, Sendable {
    /// Sections by category (`sujets_avec_cat`), else one flat list by last post.
    var groupedByCategory: Bool
    /// Collapsed sections stay listed (header only).
    var showsCollapsedSections: Bool
    /// Categories without any topic stay listed.
    var showsEmptySections: Bool
}

// Port of HFRswift/Swift/Favorites.swift (FavoritesListView display rules, FavoritesTopicListOrdering) @ 2440d79.
// Differences: GAP-030, GAP-031. A super favourite stays in its category, tinted, as legacy (`Favorites.swift:687-715, 1134` @
// 87fe0d1c, #2053).
/// Turns a favourites page into the groups the list shows (LOT-124).
///
/// Port of `FavoritesListView` (`Favorites.swift` @ 2440d79: `shouldDisplayCategorizedFavorite`, `collapsibleSectionIDs`,
/// `FavoritesTopicListOrdering.flattenedTopics`). Pure: no store, no setting, so every rule is testable on its own.
enum FavoritesPresentation {
    /// The layout to draw: with the flat sort, the on-demand view groups by category and shows every folded section, as legacy's
    /// `usesCategorizedFavoritesList` and `showsAllFavoriteSections` (`Favorites.swift:488-494` @ 87fe0d1c). In the grouped sort it
    /// changes nothing (there the button is « sections repliées », a setting). The on-demand view also lists the empty
    /// categories where the list kind allows them (`shouldShowEmptyFavoriteSections`, `:496-497`): `emptySectionsAllowed`.
    static func effectiveLayout(
        of layout: FavoritesLayoutOptions, categoriesOnDemand: Bool, emptySectionsAllowed: Bool
    ) -> FavoritesLayoutOptions {
        guard categoriesOnDemand, !layout.groupedByCategory else { return layout }
        var result = layout
        result.groupedByCategory = true
        result.showsCollapsedSections = true
        result.showsEmptySections = emptySectionsAllowed
        return result
    }

    /// The groups to show. Grouped: the categories in page order, a collapsed one keeping its header. Flat: every topic by last
    /// post, one headless group.
    static func groups(of page: FavoritesPage, options: FavoritesLayoutOptions, collapsed: Set<String>) -> [TopicGroup] {
        guard options.groupedByCategory else {
            let topics = page.topicsByLastPost
            return topics.isEmpty ? [] : [TopicGroup(id: "topics", title: nil, topics: topics)]
        }
        var result: [TopicGroup] = []
        for section in page.sections {
            let topics = section.topics
            let isCollapsed = collapsed.contains(section.id) && !topics.isEmpty
            if collapsed.contains(section.id), !options.showsCollapsedSections { continue }
            guard !topics.isEmpty || options.showsEmptySections else { continue }
            result.append(TopicGroup(
                id: section.id, title: section.forum.title, topics: topics, isCollapsible: !topics.isEmpty, isCollapsed: isCollapsed,
                opens: section.source
            ))
        }
        return result
    }

    /// Sections the user can fold: those holding a topic (legacy `collapsibleSectionIDs`, `Favorites.swift:596-598` @ 87fe0d1c).
    static func collapsibleSectionIDs(of page: FavoritesPage) -> Set<String> {
        Set(page.sections.filter { !$0.topics.isEmpty }.map(\.id))
    }

    /// Whether a favourites row shows as unread: drawn bold, which is the flag link (`LegacyTopicRowView.isBold`, legacy
    /// `Favorite.m:163-172` @ 87fe0d1c), even flagged on its last page (no pages behind, no capsule); a row without a flag link is not
    /// (operator, #1827). The one rule of « Non lu » (`TopicRowCues.announcesUnread`) and the weight. An opening in the app does not
    /// count here.
    static func isUnread(_ topic: TopicSummary) -> Bool {
        LegacyTopicRowView.isBold(topic, markedRead: false)
    }

    /// Whether `topic` is a super-favourite; a row without a topic identity never is.
    static func isSuper(_ topic: TopicSummary, in superFavorites: Set<TopicID>) -> Bool {
        topic.topicID.map(superFavorites.contains) ?? false
    }
}

extension FavoriteSection {
    /// The category the section's title opens; nil without a category id (the page's own header link is already filtered, so
    /// opening it would not match the filter control).
    var source: TopicSource? {
        categoryID.map { TopicSource.forum($0, title: forum.title) }
    }
}
