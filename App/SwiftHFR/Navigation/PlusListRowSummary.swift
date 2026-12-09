import HFRModels

// Port of HFRswift/Swift/BookmarksPlusView.swift (`makeTopic(from:)`, `:133-143`) and HFRswift/Swift/AQPlusView.swift (`topic(for:)`)
// @ 87fe0d1c. Differences: the topic number comes from the row's link when the router reads one (legacy kept only the URL);
// a page count of 1 and no last post, as legacy's `maxTopicPage = 1` (#1710).
/// The topic row a Bookmarks or Alertes Qualitay row stands for, so the shared quick-action menu (`TopicRowMenu`,
/// `.plusList`) reads it as it reads every other row.
enum PlusListRow {
    /// A row titled `title` whose message is at `link`; `target` is what the router read from that link.
    static func summary(title: String, link: String, target: ReaderTarget?) -> TopicSummary {
        var topicID: TopicID?
        if let target, case .topic(let id) = target.source { topicID = id }
        return TopicSummary(topicID: topicID, title: title, path: link, pageCount: 1, lastPagePath: link, currentPage: 1)
    }
}

extension BookmarkList {
    /// The row a bookmark stands for (`PlusListRow`).
    static func summary(of bookmark: MPStorageBookmark) -> TopicSummary {
        PlusListRow.summary(title: title(of: bookmark), link: link(of: bookmark), target: target(of: bookmark))
    }
}

extension QualityAlertsModel.Row {
    /// The row an alert stands for (`PlusListRow`): the reported message's link.
    var summary: TopicSummary {
        PlusListRow.summary(title: title, link: item.link.absoluteString, target: target)
    }
}
