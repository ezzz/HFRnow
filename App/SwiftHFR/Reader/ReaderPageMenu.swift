import SwiftUI

// Moved out of ReaderPageControls.swift unchanged (#1830, file length): port of `pageChoiceMenuItems` and
// `pageChoiceMenuFinalTargets` (MessagesView.swift:5019-5046) @ 87fe0d1c.
/// The page items shared by the bottom "N / M" menu and the top "…" overflow (#582): one list, so the two cannot drift.
struct ReaderPageMenuItems: View {
    let model: TopicReaderModel
    let maxPage: Int
    /// Opens the "Page numéro" sheet.
    let askPage: () -> Void

    var body: some View {
        ForEach(ReaderPageMenu.items(maxPage: maxPage), id: \.self) { item in
            Button(item.title) {
                if let destination = ReaderPageMenu.destination(of: item, maxPage: maxPage) {
                    Task { await model.goToPage(destination.page, atLastMessage: destination.atLastMessage) }
                } else {
                    askPage()
                }
            }
            .disabled(model.isLoading)
        }
    }
}

/// The page choices of the page menus.
enum ReaderPageMenu {
    /// One entry of the menu.
    enum Item: Hashable {
        case page(Int), ask, lastPost

        /// Legacy's labels (`pageChoiceMenuItems`, :5029-5046 @ 87fe0d1c): numbers, not "Première page" / "Dernière page",
        /// so each entry says where it leads (#821).
        var title: String {
            switch self {
            case .page(let number): "Page \(number)"
            case .ask: "Page …"
            case .lastPost: "Dernier post"
            }
        }
    }

    /// Where an item goes; nil for the prompt. "Page N" opens the top of the page, "Dernier post" the last page's last message.
    static func destination(of item: Item, maxPage: Int) -> (page: Int, atLastMessage: Bool)? {
        switch item {
        case .page(let number): (number, false)
        case .ask: nil
        case .lastPost: (maxPage, true)
        }
    }

    /// Legacy order: page 1, the prompt, the last three pages after page 1, the last post; none on a single page.
    static func items(maxPage: Int) -> [Item] {
        guard maxPage > 1 else { return [] }
        return [.page(1), .ask] + finalTargets(maxPage: maxPage).map(Item.page) + [.lastPost]
    }

    /// The last three pages after page 1, without repeats (legacy `pageChoiceMenuFinalTargets`, `MessagesView.swift:5019-5026`
    /// @ 87fe0d1c): `[3, 4, 5]` for 5 pages, `[2]` for 2, none for a single page.
    static func finalTargets(maxPage: Int) -> [Int] {
        guard maxPage > 1 else { return [] }
        return Array(max(2, maxPage - 2)...maxPage)
    }
}
