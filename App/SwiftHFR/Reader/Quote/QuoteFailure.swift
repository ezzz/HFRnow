import Foundation
import HFRModels

// Port of HFRswift/Swift/MessagesView.swift (`lastFailedQuoteTemplateURL`, `lastFailedComposerPrefillMode`, `:3174-3176`; the alert's
// titles, `:2987-2996`) @ 87fe0d1c (#1722). Differences: a failed quote of a selection is tried again with its selection; legacy's
// « Réessayer » quoted the whole message (`:4290-4294`, `:5513-5515`).
/// A quote or a reply prefill that failed: what the alert says and what « Réessayer » runs.
struct QuoteFailure: Equatable, Identifiable {
    /// The request to run again.
    enum Retry: Equatable {
        /// « Citer » on message `post`.
        case message(post: Int)
        /// « Citer extrait » or « Citer gras » on a selection of message `post`, in document `token`.
        case selection(post: Int, text: String, bold: Bool, token: Int)
        /// « Répondre » with the selected messages.
        case reply(ReplyButtonBehavior)
    }

    let id = UUID()
    /// Why it failed, in French.
    let message: String
    let retry: Retry

    /// Legacy's title for what failed.
    var title: String {
        if case .reply = retry { AlertTitles.replyFailed } else { AlertTitles.quoteFailed }
    }
}
