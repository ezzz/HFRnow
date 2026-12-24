import Foundation
import HFRModels

// Port of HFRswift/Swift/MessagesView.swift (`lastFailedQuoteTemplateURL`, `lastFailedComposerPrefillMode`, `:3174-3176`; the alert's
// titles, `:2987-2996`) @ 87fe0d1c (#1722). Differences: a failed quote of a selection is tried again with its selection; legacy's
// « Réessayer » quoted the whole message (`:4290-4294`, `:5513-5515`).
/// One quote to fetch, with all it needs: it can run again after the page changed, as legacy's from its link.
struct QuoteRequest: Equatable {
    /// A selection of the message's text.
    struct Passage: Equatable {
        let text: String
        /// « Citer gras »: the whole message, the passage in bold; else the passage alone.
        let bold: Bool
    }

    /// The links of the message to quote.
    let actions: MessageActions
    /// Where its page was served (#1661).
    let pageURL: URL?
    /// The topic it belongs to: its quote never goes into another topic's reply.
    let topic: TopicID
    /// The passage to quote; nil for the whole message.
    var passage: Passage?
    /// The reply the quote goes into when it is not the page's: a filtered post's own (#2031).
    var target: ReplyTarget?
}

/// A quote or a reply prefill that failed: what the alert says and what « Réessayer » runs.
struct QuoteFailure: Equatable, Identifiable {
    /// The request to run again.
    enum Retry: Equatable {
        /// « Citer », « Citer extrait » or « Citer gras ».
        case quote(QuoteRequest)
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
