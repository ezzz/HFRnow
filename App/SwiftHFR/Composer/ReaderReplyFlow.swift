import HFRModels
import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (MessagesView: reply action, composer cover, :5429-5443; the toast of a sent reply,
// :5782-5788) and HFRswift/Swift/AnswerView.swift (AnswerView, "Répondre" title) @ 87fe0d1c. Differences: none.
/// The reader's reply entry (LOT-084): the composer (`ReaderComposerPresenter`), legacy's notice while a quote or a reply form loads
/// (`:5358-5366`, #2051), and the reader's one toast at the top of the page (#2032, #2051).
/// The "Répondre" button is in the reader's bottom bar (`ReaderPageControls`, LOT-186), as legacy's was.
struct ReaderReplyFlow: ViewModifier {
    let model: TopicReaderModel
    /// The current account's composer; nil when logged out.
    let composer: ComposerServices?
    /// The page's web view, asked where the reader stands when a reply was sent.
    let controller: ReaderWebController?
    @State private var reply: ReplyComposerModel?

    func body(content: Content) -> some View {
        content
            .loadingPanel(model.composerLoading?.label)
            .resultToast(model.toast, dismiss: model.dismissToast)
            .task(id: model.replyConfirmation) {
                guard model.replyConfirmation != nil else { return }
                ReaderAccessibility.announce(model.replyConfirmation)
                // The model clears it after legacy's 1.6 s, whatever happens to this view meanwhile (#864).
            }
            // The reply button and every quote ask the reader; it hands over once, to the sheet that is not open yet.
            // `initial`: a request handed over before a view rebuilt by a fold is shown would otherwise never be taken,
            // and would hold the reader's composer slot (#1242).
            .onChange(of: model.pendingReply, initial: true) { _, request in
                guard request != nil, let taken = model.takePendingReply() else { return }
                guard reply == nil else { return } // a composer is open: the request was a double tap
                guard let composer, let target = taken.target ?? model.replyTarget else {
                    // The answer form went away while the quote was fetched: say so instead of dropping the quote silently.
                    model.showFailure("Réponse indisponible : la page a changé, réessayez.")
                    return
                }
                let opened = ReplyComposerModel(
                    composing: .reply(target), services: composer, quote: taken.quote, previousSource: model.replyDraftSource
                )
                model.replyDraftSource = opened.draftSource
                reply = opened
                // Now, not at the next update: nothing may take the reader's place in between (#2031).
                model.composer(.reply, isOpen: true)
            }
            .modifier(ReaderComposerPresenter(composer: $reply) { _, reason in
                let nearPageEnd = controller?.isNearPageEnd ?? false
                model.writeOutcome = ReaderWriteOutcome(closing: reason)
                Task { await model.composerDidClose(reason, nearPageEnd: nearPageEnd) }
            })
            // The page under the composer ignores its taps while it is open (#653). `initial`: a view rebuilt over a
            // kept model (a fold or unfold swaps the roots) starts with no composer, and must free the slot the old one held.
            // The state is read in the action: the hand-over above may have opened the composer in this same pass.
            .onChange(of: reply != nil, initial: true) { _, _ in model.composer(.reply, isOpen: reply != nil) }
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
