import HFRModels

// Port of HFRswift/Swift/Common.swift (TopicOpenPolicy, `:2674-2750`; its caller TopicListRowView.defaultOpenTarget, `:3466-3476`)
// @ 87fe0d1c. Differences: `.privateMessages` is `MessageListModel.openingTarget(of:)` and `.generic` is the row's own link
// (`PlusListRowSummary`), both already as legacy; a link that is no forum page is passed over for the next one.
/// Where a tap on a topic row opens the topic, by the list the row is in (#1715).
enum TopicOpenPolicy {
    /// The list a row is opened from (legacy `TopicOpenContext`).
    enum Context: Equatable, Sendable {
        /// A category or sub-forum list, by the filter its page was asked with (legacy `.forum(selectedFlag:)`).
        case forum(filter: TopicListFilter)
        /// « Drapeaux & Favoris » (legacy `.favorites`).
        case flagsAndFavorites
        /// « Favoris uniquement » (legacy `.favoritesOnly`). `isMarkedRead`: the row was opened or marked « Lu » since the list was
        /// loaded; legacy sets `isViewed` then (`Favorites.swift:931, 1187`), and this rule reads it.
        case favoritesOnly(isMarkedRead: Bool)
        /// The forum search results (legacy `.globalSearch`).
        case globalSearch
    }

    /// Where `topic` opens from `context`; nil when the row names no topic page.
    static func opening(of topic: TopicSummary, in context: Context) -> TopicOpening? {
        switch context {
        case .forum(let filter):
            // Read when the page was loaded (legacy `isViewedFromForumAtLoad`, `ObjCTopicListParser.m:374-388`): what was opened or
            // marked « Lu » since does not count here, and the read mark wins over the flag link.
            if topic.readState == .read { return atLastPost(of: topic, else: [topic.lastPagePath, topic.path]) }
            if topic.flagPath == nil, filter != .all { return atLastPost(of: topic, else: [topic.path]) }
            return atOwnLink(of: topic)
        case .flagsAndFavorites:
            return atOwnLink(of: topic)
        case .favoritesOnly(let isMarkedRead):
            // Legacy `isViewed`: no flag link when loaded (`Favorite.m:163-172`), or opened or marked « Lu » since.
            guard isMarkedRead || topic.flagPath == nil else { return atOwnLink(of: topic) }
            return atLastPost(of: topic, else: [topic.lastPagePath, topic.path])
        case .globalSearch:
            if let hit = topic.searchHit, let target = ReaderTarget(link: hit.postPath, fallbackTopic: topic.topicID) {
                return TopicOpening(target: target)
            }
            // Legacy opens a result without a match at its title's link, never at a flag.
            var row = topic
            row.flagPath = nil
            return ReaderTarget(opening: row).map { TopicOpening(target: $0) }
        }
    }

    /// The flag link, else the row's own link. A favourites row without a flag link has its last post's link as its own (LOT-024).
    private static func atOwnLink(of topic: TopicSummary) -> TopicOpening? {
        guard let target = ReaderTarget(opening: topic) else { return nil }
        let isLastPost = topic.flagPath == nil && topic.path == topic.lastPost?.path
        return TopicOpening(target: target, atLastMessage: isLastPost && namesNoMessage(target))
    }

    /// The last post's link, else the first of `links` that opens, else the topic's last page (legacy `fallbackPage: maxPage`).
    private static func atLastPost(of topic: TopicSummary, else links: [String]) -> TopicOpening? {
        if let path = topic.lastPost?.path, let target = ReaderTarget(link: path, fallbackTopic: topic.topicID) {
            return TopicOpening(target: target, atLastMessage: namesNoMessage(target))
        }
        for link in links {
            if let target = ReaderTarget(link: link, fallbackTopic: topic.topicID) { return TopicOpening(target: target) }
        }
        return topic.topicID.map { TopicOpening(target: ReaderTarget(source: .topic($0), page: topic.pageCount)) }
    }

    /// HFR's last-post links end in `#bas`, the end of the page, not in a message's `#t<numreponse>` (`R121e`, `R1233a`): the reader then
    /// opens at the page's last message, as legacy scrolls to that anchor (`MessagesView.swift:3430-3434, 1497-1547`).
    private static func namesNoMessage(_ target: ReaderTarget) -> Bool {
        target.anchor == nil && target.numreponse == nil
    }
}
