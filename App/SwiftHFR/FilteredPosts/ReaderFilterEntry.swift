import HFRModels
import SwiftUI

// Port of HFRswift/Swift/Favorites.swift (onFilterPosts, :412-434, :1169-1176) @ 87fe0d1c. Differences: the reader's « … » menu
// offers it wherever the topic was opened (#1554, operator decision on #1537), not only from a Catégories or Favoris row; a
// reader the root hosts starts it at the page on screen (a row's resume position is the host's own start, `ReaderColumn`).
extension EnvironmentValues {
    /// The post filter the readers outside Catégories and Favoris start (search, Plus, a followed link, the sidebar); nil in a
    /// reader that must not filter (the offline copy). The root shows its banner and result sheet (`filteredPosts`).
    @Entry var readerFiltering: FilteredPostsModel?
}

/// When a reader offers « Filtrer les posts », and what it starts.
@MainActor
enum ReaderFilterEntry {
    /// What the filter starts on: a public topic's number, title and the page on screen (legacy filters public topics only;
    /// a private conversation has no number in the forum's categories, `ParseMessagesOperation` reads public pages).
    struct Start: Equatable {
        let topic: TopicID
        let title: String
        let page: Int
        let maxPage: Int
    }

    /// The start for `page`, nil for a page not loaded yet, without a topic number or of a private conversation.
    static func start(for page: ReaderPage?) -> Start? {
        guard let page, let topic = page.topicID, topic.category != .privateMessages else { return nil }
        return Start(topic: topic, title: page.title, page: page.currentPage, maxPage: page.maxPage)
    }

    /// The menu action of a reader: the host's own (`explicit`, a row's resume position) when it gave one, else `fallback`'s
    /// run on the page shown; nil hides the entry.
    static func action(
        explicit: (() -> Void)?, fallback: FilteredPostsModel?, page: ReaderPage?
    ) -> (() -> Void)? {
        if let explicit { return explicit }
        guard let fallback, let start = start(for: page) else { return nil }
        return {
            fallback.start(topic: start.topic, title: start.title, page: start.page, after: nil, knownMaxPage: start.maxPage)
        }
    }

    /// A filter run is reading pages, in the model the entry runs on (#1162).
    static func isBusy(explicit: (() -> Void)?, explicitBusy: Bool, fallback: FilteredPostsModel?) -> Bool {
        explicit == nil ? (fallback?.isBusy ?? false) : explicitBusy
    }
}
