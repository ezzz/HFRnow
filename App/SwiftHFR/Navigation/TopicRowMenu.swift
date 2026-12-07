import HFRModels
import SwiftUI

/// The page-number prompt of a row menu ("Page numéro…", legacy `pagePickerSheet`), shared by the topic list, the MP list and the
/// search results. It owns its text (seeded with the row's suggested page) and validates through `PageEntryRule`, so « Aller » is
/// off for a page the topic does not have instead of closing the prompt on nothing (#1535).
struct TopicPagePrompt: ViewModifier {
    /// The row being asked about; nil closes the prompt.
    @Binding var topic: TopicSummary?
    let open: (TopicSummary, TopicOpening) -> Void
    /// What the member typed for the row asked about; nil until they type, so the field shows the suggested page.
    @State private var typed: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: topic) { typed = nil }
            .alert(
                PageEntryRule.title, isPresented: Binding(get: { topic != nil }, set: { if !$0 { topic = nil } }), presenting: topic
            ) { topic in
                let rule = PageEntryRule(total: topic.pageCount)
                let text = typed ?? "\(TopicQuickActions.suggestedPage(of: topic))"
                TextField(rule.placeholder, text: Binding(get: { text }, set: { typed = $0 })).keyboardType(.numberPad)
                Button("Annuler", role: .cancel) {}
                Button("Aller") {
                    if let page = rule.page(fromEntry: text), let opening = TopicQuickActions.page(page, of: topic) { open(topic, opening) }
                }
                .disabled(!rule.canSubmit(entry: text))
            } message: { topic in
                Text(PageEntryRule(total: topic.pageCount).message)
            }
    }
}

// Port of HFRswift/Swift/Common.swift (TopicListRowView.quickActionsMenuContent, `:3558-3600`) @ 87fe0d1c, for the topic lists, the
// MP rows (`MPListView.swift:845`) and the search results (`ForumSearchView.swift:346-360`). Differences: GAP-028, GAP-110, GAP-130;
// an entry that cannot run is left out instead of shown (#1162), « Page numéro… » asks in an alert (legacy: a sheet), and « Copier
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
