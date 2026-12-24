// Port of HFRswift/Swift/Common.swift (TopicPageRefreshProbePolicy, `:1935-1956`) @ 87fe0d1c. Differences: none.
/// Whether a refresh looks for a page HFR opened since: only at the end of the last known page, when the refreshed page still
/// names no later one (#1700).
struct TopicPageRefreshProbePolicy: Equatable, Sendable {
    /// The page on screen and the topic's last known page before the refresh.
    let previousPage: Int
    let previousMaxPage: Int
    /// The same two as the refresh brought them.
    let loadedPage: Int
    let loadedMaxPage: Int
    /// The refresh was asked with the page's end on screen (legacy `initialScrollToBottom`).
    let atPageEnd: Bool

    /// The page to ask for; nil when there is nothing to look for.
    var nextPageToProbe: Int? {
        guard atPageEnd else { return nil }
        guard previousPage >= previousMaxPage else { return nil }
        guard loadedPage >= previousMaxPage else { return nil }
        guard loadedMaxPage <= previousMaxPage else { return nil }
        return previousMaxPage + 1
    }

    /// The topic's last page once the probe answered. The pager's own number wins: a page asked for past the end keeps its number
    /// in its URL and is no new page.
    static func mergedMaxPage(currentMaxPage: Int, probeCurrentPage: Int?, probeMaxPage: Int?) -> Int {
        if let probeMaxPage { return max(currentMaxPage, probeMaxPage, 1) }
        return max(currentMaxPage, probeCurrentPage ?? 0, 1)
    }
}
