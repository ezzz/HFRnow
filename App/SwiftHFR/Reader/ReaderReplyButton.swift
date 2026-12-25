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
    /// Logged in, and a page of messages served to the member without an answer form: a locked topic (`R122a`: no
    /// `#repondre_form`, no bottom answer link). Greyed and disabled, « Sujet fermé ». A page without the form for another
    /// reason reads the same (operator, 2026-12-03): a ban or a category one may not post in (not captured), a private
    /// conversation its owner deleted (`RU2`), a form link the parser refuses (host or scheme, LOT-033).
    case closed(symbol: String)

    /// The button for this page; nil draws none: the « Pas d'icône » setting; no account; a page HFR served anonymously
    /// (`ReaderPage.servedLoggedIn`: an expired session gets `R20`/`R31`, whose missing form says nothing of the topic); a page
    /// without messages (the maintenance page, a `.hop` notice); or a form whose link `TopicReaderModel.replyTarget` refuses
    /// (another topic or port), which is a parser slip, not a closed topic.
    /// Nor is there one on an iPhone in compact height, landscape (`hidesInCompactHeight`).
    static func of(behavior: ReplyButtonBehavior, loggedIn: Bool, page: Page, isHiddenByHeight: Bool = false) -> ReaderReplyButton? {
        guard loggedIn, behavior != .hidden, !isHiddenByHeight else { return nil }
        // `forum` draws the pencil, `quick` the plus (legacy `replyButtonSystemImage`).
        let symbol = behavior == .forum ? "square.and.pencil" : "plus"
        if page.hasReplyTarget { return .active(symbol: symbol) }
        guard !page.hasAnswerForm, page.servedLoggedIn, page.hasMessages else { return nil }
        return .closed(symbol: symbol)
    }

    /// Legacy hides the button on an iPhone in compact height (`shouldHideReplyComposerButton`, `MessagesView.swift:3274-3279`
    /// @ 87fe0d1c, #2030). An iPad keeps it whatever its window's height, and so does the iPhone Duo's inner screen (regular height).
    static func hidesInCompactHeight(isPhone: Bool, isCompactHeight: Bool) -> Bool { isPhone && isCompactHeight }

    /// What the rule reads of the page on screen.
    struct Page: Equatable {
        var servedLoggedIn: Bool
        var hasMessages: Bool
        var hasAnswerForm: Bool
        var hasReplyTarget: Bool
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
