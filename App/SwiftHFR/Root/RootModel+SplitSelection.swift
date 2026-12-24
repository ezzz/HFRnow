import Foundation

extension RootModel {
    /// What the split root's detail column shows a reader for, by destination: one id per topic or conversation, nil when it
    /// shows a placeholder instead, a selection whose row names no page included (#1872: the column's "has content" is what its
    /// view shows, so the list column is never hidden beside a placeholder; legacy `activeTopicTarget`,
    /// `MainWindow.swift:2093-2108` @ 87fe0d1c).
    var splitDetailTopic: String? {
        switch sidebarDestination {
        case .tab(.categories): categories.selectedHasReader ? categories.selectedTopic?.id : nil
        case .tab(.favorites): favorites.selectedHasReader ? favorites.selectedTopic?.id : nil
        case .tab(.messages): messages.selectedHasReader ? messages.selected?.id : nil
        case .plus(let entry): detailReaders[entry].map { "\(entry):\($0.requested.source)" }
        case .tab(.more): nil
        }
    }

    /// The category whose list the content column shows on Catégories, nil on the category list and on another destination. Opening a
    /// category or going back shows two columns again; one of its sub-forums is the same list (`showTopicsForForum`,
    /// `showCategoriesRoot`, `MainWindow.swift:2221-2241` @ 87fe0d1c).
    var splitCategory: String? {
        guard sidebarDestination == .tab(.categories), let source = categories.selectedSource else { return nil }
        return categories.forums.loader.value?.section(containing: source)?.title ?? source.title
    }

    /// How many topic selections the destination's list made, the topic already open included: what lets the Duo's portrait split
    /// close its list column on a re-tap, which `splitDetailTopic` does not see change (legacy `selectTopic`,
    /// `MainWindow.swift:2213-2217` @ 87fe0d1c, #1852).
    var splitSelectionCount: Int {
        switch sidebarDestination {
        case .tab(.categories): categories.selectionCount
        case .tab(.favorites): favorites.selectionCount
        case .tab(.messages): messages.selectionCount
        case .plus: plusOpenings
        case .tab(.more): 0
        }
    }
}
