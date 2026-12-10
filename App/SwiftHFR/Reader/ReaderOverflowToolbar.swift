import HFRModels
import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (the toolbar `Menu`, :5575-5604) @ 87fe0d1c. Differences: legacy's menu is Rechercher,
// Répondre, a divider, the page items; SwiftHFR's overflow also holds Hors ligne and Filtrer (secondary actions of the system
// overflow). Répondre is a bottom-bar button (`ReaderPageControls`, LOT-186 D2), so it is in the overflow only when « Bouton + »
// is « Pas d'icône » and the bar has none (#1452, operator decision 2026-11-28): the one plain reply path then. GAP-102.
/// What the reader's system "…" overflow holds and in which order: legacy puts Rechercher first and the page items last.
enum ReaderOverflow {
    enum Entry: Hashable, Sendable { case search, reply, participants, offline, filter, pages }

    /// The present entries, in menu order (#645, #1452, #901): Rechercher, Répondre, Participants (a group MP only), then the
    /// rest. Pure so the order is pinned by a test.
    static func entries(
        search: Bool, reply: Bool = false, participants: Bool = false, offline: Bool, filter: Bool, pages: Bool
    ) -> [Entry] {
        let order: [(Entry, Bool)] = [
            (.search, search), (.reply, reply), (.participants, participants), (.offline, offline), (.filter, filter),
            (.pages, pages)
        ]
        return order.filter(\.1).map(\.0)
    }

    /// The overflow's « Répondre »: whether it is offered and whether a quote fetch makes it busy (as the bar's button).
    struct ReplyItem {
        let offered: Bool
        let busy: Bool
        let action: () -> Void
    }

    /// « Répondre » is in the overflow only when the bottom bar has no reply button (« Bouton + » = « Pas d'icône »), and then
    /// only with an account and an answer form, as the bar's active button (`ReaderReplyButton`), and not under an open composer.
    /// Without a form it stays out, as legacy's menu item (`MessagesView.swift:5587` @ 87fe0d1c), even logged in (#1650).
    static func offersReply(behavior: ReplyButtonBehavior, hasComposer: Bool, hasReplyTarget: Bool, suspended: Bool) -> Bool {
        behavior == .hidden && hasComposer && hasReplyTarget && !suspended
    }
}

extension TopicReaderModel {
    /// The overflow's reply item: the same `requestReply()` as the bottom-bar button, disabled while a quote loads.
    func overflowReply(behavior: ReplyButtonBehavior, hasComposer: Bool) -> ReaderOverflow.ReplyItem {
        ReaderOverflow.ReplyItem(
            offered: ReaderOverflow.offersReply(
                behavior: behavior, hasComposer: hasComposer, hasReplyTarget: replyTarget != nil, suspended: suspendsPageInteractions),
            busy: isLoadingQuote, action: { Task { await self.requestReply() } })
    }
}

/// The reader's overflow items in one `.toolbar`: separate `.toolbar` modifiers are ordered by the system in its own way
/// (the outermost first), so one content value declares the order and only that order.
struct ReaderOverflowToolbar: ToolbarContent {
    let entries: [ReaderOverflow.Entry]
    let search: () -> Void
    let reply: ReaderOverflow.ReplyItem
    let offline: AnyView
    let filter: () -> Void
    let filterIsBusy: Bool
    let pages: AnyView
    /// Opens the group MP's list of participants (#901).
    var participants: () -> Void = {}

    // One `if` per entry, in `ReaderOverflow.entries`' order, not a `ForEach` over it: a `ForEach` is toolbar content only with the iOS 27
    // SDK (the iOS 26 SDK of the `ios26` smoke job refuses it, #1740), while `if` is a `ToolbarContentBuilder` construct on both. The order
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
        if entries.contains(.participants) {
            ToolbarItem(placement: .secondaryAction) {
                Button(action: participants) { Label("Participants", systemImage: "person.2") }
                    .menuItemsInLabelColor()
            }
        }
        if entries.contains(.offline) {
            ToolbarItem(placement: .secondaryAction) { offline.menuItemsInLabelColor() }
        }
        if entries.contains(.filter) {
            ToolbarItem(placement: .secondaryAction) {
                Button(action: filter) { Label("Filtrer les posts", systemImage: "line.3.horizontal.decrease") }
                    .disabled(filterIsBusy)
                    .menuItemsInLabelColor()
            }
        }
        if entries.contains(.pages) {
            // A Section, so the separator before the page items is explicit (legacy `Divider()`, :4718-4720 @ 2440d79).
            ToolbarItemGroup(placement: .secondaryAction) { Section { pages }.menuItemsInLabelColor() }
        }
    }
}
