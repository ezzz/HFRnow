// Port of HFRswift/Swift/TopicSearchService.swift (TopicSearchContext, its word and pseudo) @ 87fe0d1c. Differences: no filter nor
// position (#491, captures).
/// The query of a search that found a message, kept by the reader that shows it so its search sheet reopens with it (#1703).
struct TopicSearchCriteria: Equatable, Sendable {
    var word = ""
    var author = ""
}

extension TopicReaderModel {
    /// Opens the match of `criteria`: this reader scrolls to it, or the reader opened above it does. The one that shows the match
    /// keeps the query, as legacy's search-results reader (`handleSearchResult`, `MessagesView.swift:4705-4733` @ 87fe0d1c); a
    /// reader without a match keeps none, so its search starts empty (`openTopicSearchSheet`, `:4686-4692`).
    func followSearchMatch(_ target: ReaderTarget, criteria: TopicSearchCriteria) {
        let covered = linkedReader
        follow(target)
        if let opened = linkedReader {
            // A reader already above took the tap first (`follow` ignored the match): it shows no match of this search.
            if covered == nil { opened.searchCriteria = criteria }
        } else if !suspendsPageInteractions {
            searchCriteria = criteria
        }
    }
}
