import HFRModels
import SwiftUI

// Port of HFRswift/Swift/Common.swift (TopicPagePickerSheet presented by `pagePickerSheet`, `:3092-3190`, `:3724-3731`) @ 87fe0d1c.
// Differences: it is the reader's `ReaderPageSheet` itself (its quick-button tint: see there), and its « Valider »
// only offers a page the topic has (#1535, `PageEntryRule`).
/// The page-number prompt of a row menu ("Page numéro…"), shared by the topic list, Favoris, the MP list and the search results: the
/// reader's sheet (first | number | last, -10 | -1 | +1 | +10), opened on the row's suggested page (#949). A refused entry never
/// submits: the sheet validates through `PageEntryRule` (#1535).
struct TopicPagePrompt: ViewModifier {
    /// The row being asked about; nil closes the sheet.
    @Binding var topic: TopicSummary?
    let open: (TopicSummary, TopicOpening) -> Void

    /// What the sheet opens on: the row's suggested page, and the topic's last page.
    static func sheetPages(of topic: TopicSummary) -> (current: Int, last: Int) {
        (TopicQuickActions.suggestedPage(of: topic), topic.pageCount)
    }

    /// What a page chosen in the sheet opens; nil outside the topic's pages (legacy ignores it).
    static func opening(for page: Int, of topic: TopicSummary) -> TopicOpening? {
        TopicQuickActions.page(page, of: topic)
    }

    func body(content: Content) -> some View {
        content.sheet(item: $topic) { topic in
            let pages = Self.sheetPages(of: topic)
            ReaderPageSheet(currentPage: pages.current, maxPage: pages.last) { page in
                if let opening = Self.opening(for: page, of: topic) { open(topic, opening) }
            }
        }
    }
}

// Port of HFRswift/Swift/Common.swift (TopicListRowView.quickActionsMenuContent, `:3558-3600`) @ 87fe0d1c, for the topic lists, the
// MP rows (`MPListView.swift:845`) and the search results (`ForumSearchView.swift:346-360`). Differences: GAP-028, GAP-110, GAP-130;
// an entry that cannot run is left out instead of shown (#1162), « Page numéro… » opens the reader's sheet (#949), and « Copier
// le lien » announces « Lien copié » to VoiceOver.
/// The quick-action entries of a row menu (topic lists, MP list, search results), legacy order; what cannot run is left out (#1162).
struct TopicRowMenu: View {
    let topic: TopicSummary
    let context: TopicRowMenuContext
    /// Opens a page the menu names; nil (a list with no reader to open into) leaves out every entry that opens one.
    let open: ((TopicSummary, TopicOpening) -> Void)?
    /// Asks for a page number for this row (the owner presents `TopicPagePrompt`).
    let askPage: (TopicSummary) -> Void

    var body: some View {
        ForEach(TopicQuickActions.menu(of: topic, in: context), id: \.self) { entry in
            switch entry {
            case .searchMatch(let opening):
                openButton("Dernière correspondance", "magnifyingglass", opening)
            case .firstPage(let opening):
                openButton("Première page", "backward.end", opening)
            case .lastPage(let opening):
                openButton("Dernière page", "forward.end", opening)
            case .lastReply(let opening):
                openButton("Dernière réponse", "text.append", opening)
            case .pagePrompt:
                if open != nil { Button("Page numéro…", systemImage: "number") { askPage(topic) } }
            case .copyLink(let link):
                Button("Copier le lien", systemImage: "doc.on.doc") {
                    AccessibilityNotification.Announcement(LinkClipboard.copy(link)).post()
                }
            }
        }
    }

    @ViewBuilder
    private func openButton(_ title: LocalizedStringKey, _ symbol: String, _ opening: TopicOpening) -> some View {
        if let open { Button(title, systemImage: symbol) { open(topic, opening) } }
    }
}
