import Foundation
import HFRModels

// Port of HFRswift/Swift/BookmarksPlusView.swift (`makeTopic(from:)`, `:139-149`) and HFRswift/Swift/AQPlusView.swift (`topic(for:)`,
// `:370-380`, `pageNumber(for:)`) @ 87fe0d1c. Differences: the topic number comes from the row's link when the router reads one
// (legacy kept only the URL), which the page picker uses to build page N; the entries are legacy's (`TopicQuickActions.plusListMenu`).
/// The topic row a Bookmarks or Alertes Qualitay row stands for, so the shared quick-action menu (`TopicRowMenu`,
/// `.plusList`) reads it as it reads every other row (#1710).
enum PlusListRow {
    /// A row titled `title` whose message is at `link`; `target` is what the router read from that link; `page` the topic page
    /// the link names, which stands for the row's whole page count as in legacy (`curTopicPage = maxTopicPage = page`): a bookmark
    /// has none (1), an alert has its message's.
    static func summary(title: String, link: String, target: ReaderTarget?, page: Int = 1) -> TopicSummary {
        var topicID: TopicID?
        if let target, case .topic(let id) = target.source { topicID = id }
        return TopicSummary(topicID: topicID, title: title, path: link, pageCount: page, lastPagePath: link, currentPage: page)
    }

    /// The page a link names: its `page` parameter, else the `_<page>.htm` of a canonical path, else 1 (legacy `pageNumber(for:)`).
    static func page(of url: URL) -> Int {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        if let text = QueryParameter.single("page", in: items), let page = PositiveInteger.parse(text) { return page }
        return CanonicalTopicPath(path: url.path(percentEncoded: true))?.page ?? 1
    }
}

extension BookmarkList {
    /// The row a bookmark stands for (`PlusListRow`).
    static func summary(of bookmark: MPStorageBookmark) -> TopicSummary {
        PlusListRow.summary(title: title(of: bookmark), link: link(of: bookmark), target: target(of: bookmark))
    }
}

extension QualityAlertsModel.Row {
    /// The row an alert stands for (`PlusListRow`): the reported message's link, with the page that link names.
    var summary: TopicSummary {
        PlusListRow.summary(title: title, link: item.link.absoluteString, target: target, page: PlusListRow.page(of: item.link))
    }
}
