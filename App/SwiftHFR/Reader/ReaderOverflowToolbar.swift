import HFRModels
import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (the toolbar `Menu`, :5575-5604) @ 87fe0d1c. Differences: legacy's menu is Rechercher,
// Répondre, a divider, the page items; SwiftHFR's overflow holds the same, Répondre whatever « Bouton + » says (#2029). GAP-102.
/// What the reader's system "…" overflow holds and in which order: legacy puts Rechercher first and the page items last.
enum ReaderOverflow {
    enum Entry: Hashable, Sendable { case search, reply, pages }

    /// The present entries, in menu order (#645, #1452): Rechercher, Répondre, then the pages. Pure so the order is pinned by a test.
    static func entries(search: Bool, reply: Bool = false, pages: Bool) -> [Entry] {
        let order: [(Entry, Bool)] = [(.search, search), (.reply, reply), (.pages, pages)]
        return order.filter(\.1).map(\.0)
    }

    /// The overflow's « Répondre »: whether it is offered and whether a quote fetch makes it busy (as the bar's button).
    struct ReplyItem {
        let offered: Bool
        let busy: Bool
        let action: () -> Void
    }

    /// « Répondre » is in the overflow whenever the page has an answer form, whatever « Bouton + » says, as legacy
    /// (`topicAnswerURL != nil`, `MessagesView.swift:5587-5600` @ 87fe0d1c, #2029); not under an open composer.
    static func offersReply(hasComposer: Bool, hasReplyTarget: Bool, suspended: Bool) -> Bool {
        hasComposer && hasReplyTarget && !suspended
    }
}

extension TopicReaderModel {
    /// The overflow's reply item: `requestReply(.forum)`, as legacy's menu item (`MessagesView.swift:5589` @ 87fe0d1c), disabled while a
    /// quote loads.
    func overflowReply(hasComposer: Bool) -> ReaderOverflow.ReplyItem {
        ReaderOverflow.ReplyItem(
            offered: ReaderOverflow.offersReply(
                hasComposer: hasComposer, hasReplyTarget: replyTarget != nil, suspended: suspendsPageInteractions),
            busy: isLoadingQuote, action: { Task { await self.requestReply(.forum) } })
    }
}

/// The reader's overflow items in one `.toolbar`: separate `.toolbar` modifiers are ordered by the system in its own way
/// (the outermost first), so one content value declares the order and only that order.
struct ReaderOverflowToolbar: ToolbarContent {
    let entries: [ReaderOverflow.Entry]
    let search: () -> Void
    let reply: ReaderOverflow.ReplyItem
    let pages: AnyView

    // One `if` per entry, in `ReaderOverflow.entries`' order, not a `ForEach` over it: a `ForEach` is toolbar content only with the iOS 27
    // SDK (the iOS 26 SDK refuses it, #1740), while `if` is a `ToolbarContentBuilder` construct on both. The order
    // below must match the one `entries(...)` returns (a test pins `entries`, not this body): change both together.
    @ToolbarContentBuilder
    var body: some ToolbarContent {
        if entries.contains(.search) {
            ToolbarItem(placement: .secondaryAction) {
                Button(action: search) { Label("Rechercher dans le sujet", systemImage: "magnifyingglass") }
                    .menuItemsInLabelColor()
            }
        }
        if entries.contains(.reply) {
            ToolbarItem(placement: .secondaryAction) {
                Button(action: reply.action) { Label("Répondre", systemImage: "square.and.pencil") }
                    .disabled(reply.busy)
                    .menuItemsInLabelColor()
            }
        }
        if entries.contains(.pages) {
            // A Section, so the separator before the page items is explicit (legacy `Divider()`, :4718-4720 @ 2440d79).
            ToolbarItemGroup(placement: .secondaryAction) { Section { pages }.menuItemsInLabelColor() }
        }
    }
}
