import HFRModels

// Port of HFRswift/Swift/MessagesView.swift (bottom-bar reply button :5680-5691, its flag :3276-3279) @ 87fe0d1c. Differences:
// legacy draws its button whatever the page, and on a page without `#repondre_form` it opens a composer with no topic URL that
// fails on send (« URL manquante », `AnswerView.swift:1462-1467`); here a page without the form shows the button greyed and
// disabled, « Sujet fermé » (deliberate difference, operator decision of 2026-12-03, #1650). Logged out, the page has no form
// either (`R20`, `R31`): no button there, signing in is the way to answer. GAP-1650.
/// The reader's reply button (bottom bar, side column, strip above a tab bar): what `reply_button_behavior` and the page allow.
enum ReaderReplyButton: Equatable {
    /// The page has its answer form: the button opens the composer.
    case active(symbol: String)
    /// Logged in, and the page has no answer form: a locked topic (`R122a`: no `#repondre_form`, no bottom answer link).
    /// Greyed and disabled, « Sujet fermé ». A page without the form for another reason (a ban, a category one may not post
    /// in: not captured) reads the same (operator, 2026-12-03).
    case closed(symbol: String)

    /// The button for this page; nil draws none: the « Pas d'icône » setting, logged out, or a form whose link is refused
    /// (`TopicReaderModel.replyTarget`: another topic or port), which says nothing of a closed topic.
    static func of(
        behavior: ReplyButtonBehavior, loggedIn: Bool, hasAnswerForm: Bool, hasReplyTarget: Bool
    ) -> ReaderReplyButton? {
        guard loggedIn, behavior != .hidden else { return nil }
        // `forum` draws the pencil, `quick` the plus (legacy `replyButtonSystemImage`).
        let symbol = behavior == .forum ? "square.and.pencil" : "plus"
        if hasReplyTarget { return .active(symbol: symbol) }
        return hasAnswerForm ? nil : .closed(symbol: symbol)
    }

    var symbol: String {
        switch self {
        case .active(let symbol), .closed(let symbol): symbol
        }
    }

    var isClosed: Bool {
        if case .closed = self { true } else { false }
    }

    /// The button's title, which the icon-only bars read out as its accessibility label.
    var title: String { isClosed ? "Sujet fermé" : "Répondre" }
}
