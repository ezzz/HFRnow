import HFRModels
import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (MessagesView: reply action, composer sheet) and HFRswift/Swift/AnswerView.swift
// (AnswerView, "Répondre" title) @ 2440d79. Differences: HFR's own confirmation shown above the page; legacy's full-screen cover
// on an iPhone, a sheet on an iPad (#855, `ComposerPlacement`).
/// The reader's reply entry (LOT-084): the composer (`ReaderComposerPresenter`), and HFR's confirmation above the page once a reply
/// is confirmed.
/// The "Répondre" button is in the reader's bottom bar (`ReaderPageControls`, LOT-186), as legacy's was.
struct ReaderReplyFlow: ViewModifier {
    let model: TopicReaderModel
    /// The current account's composer; nil when logged out.
    let composer: ComposerServices?
    @State private var reply: ReplyComposerModel?

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top) {
                if model.error == nil, let confirmation = model.replyConfirmation {
                    ConfirmationBanner(text: confirmation, surface: .glass, close: model.clearReplyConfirmation)
                }
            }
            .task(id: model.replyConfirmation) {
                guard model.replyConfirmation != nil else { return }
                ReaderAccessibility.announce(model.replyConfirmation)
                // The model clears it after `ConfirmationAutoDismiss.delay`, whatever happens to this view meanwhile (#864).
            }
            // The reply button and every quote ask the reader; it hands over once, to the sheet that is not open yet.
            .onChange(of: model.pendingReply) { _, request in
                guard request != nil, let taken = model.takePendingReply() else { return }
                guard reply == nil else { return } // a composer is open: the request was a double tap
                guard let composer, let target = taken.target ?? model.replyTarget else {
                    // The answer form went away while the quote was fetched: say so instead of dropping the quote silently.
                    model.showMenuFeedback("Réponse indisponible : la page a changé, réessayez.")
                    return
                }
                reply = ReplyComposerModel(target: target, services: composer, quote: taken.quote)
                // Now, not at the next update: nothing may take the reader's place in between (#2031).
                model.composer(.reply, isOpen: true)
            }
            // Legacy's full-screen cover on an iPhone (#855), a sheet on an iPad.
            .modifier(ReaderComposerPresenter(composer: $reply) { _, reason in
                model.writeOutcome = ReaderWriteOutcome(closing: reason)
                Task { await model.composerDidClose(reason) }
            })
            // The page under the composer ignores its taps while it is open (#653). `initial`: a view rebuilt over a
            // kept model (a fold or unfold swaps the roots) starts with no composer, and must free the slot the old one held.
            .onChange(of: reply != nil, initial: true) { _, isOpen in model.composer(.reply, isOpen: isOpen) }
            // Legacy's alert of a failed prefill (`MessagesView.swift:5511-5520` @ 87fe0d1c, #1722).
            .alert(
                model.quoteFailure?.title ?? "",
                isPresented: Binding(get: { model.quoteFailure != nil }, set: { if !$0 { model.quoteFailure = nil } }),
                presenting: model.quoteFailure
            ) { failure in
                Button("Réessayer") { Task { await model.retryQuote(failure.retry) } }
                Button("OK", role: .cancel) {}
            } message: { failure in
                Text(failure.message)
            }
    }
}
