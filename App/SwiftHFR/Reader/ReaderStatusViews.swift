import SwiftUI

// Moved out of TopicReaderView.swift, which reached SwiftLint's `file_length` with the reader chrome of group R (#924).
/// What the reader shows over its web view: the first load, its failure, an empty page.
struct ReaderStateOverlay: View {
    let model: TopicReaderModel
    let retry: () async -> Void
    let refresh: @MainActor () async -> Void

    var body: some View {
        // A base that always exists and fills the space with no minimum: over a shown page `content` builds no view. It takes no
        // touch, so the page under it keeps them.
        Color.clear
            .allowsHitTesting(false)
            .overlay { content }
    }

    @ViewBuilder
    private var content: some View {
        switch ReaderOverlay(
            error: model.error, isLoading: model.isLoading, page: model.page, hasShownDocument: model.hasShownDocument
        ) {
        case .failed(let error):
            // In place of the page, as legacy: opaque. "Réessayer" does nothing under an open composer (#653): dimmed.
            LoadFailureView(error: error, style: .reader, retry: retry)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.background)
                .disabled(model.suspendsPageInteractions)
        case .loading:
            ScreenStateView(state: .loading, style: .reader, retry: retry)
        case .emptyPage(let notice):
            EmptyStateView(
                title: "Aucun message", symbol: "text.bubble", message: notice ?? "Cette page ne contient aucun message.",
                refresh: refresh
            )
        case .none:
            EmptyView()
        }
    }
}

/// The reader's short messages, the filtered posts included (LOT-159, #2031): legacy's one toast at the top (`showSuccessToast`,
/// `MessagesView.swift:5162-5176, 5782-5788` @ 87fe0d1c, #2051), where the newest message replaces the one before.
/// The model owns the timer (`menuFeedbackTimer`), so a covered or rebuilt view cannot leave the text up or cut it short (#1541).
extension TopicReaderModel {
    /// The toast on screen: a confirmed write, or the result of the last action.
    var toast: ResultToastState? {
        replyConfirmation.map { ResultToastState(text: $0, isSuccess: true) } ?? menuFeedbackState.toast
    }

    /// Hides it: a tap, or VoiceOver's « Fermer ».
    func dismissToast() {
        clearReplyConfirmation()
        clearMenuFeedback(serial: menuFeedbackSerial)
    }

    /// The result of the last action, nil when none shows.
    var menuFeedback: String? { menuFeedbackState.text }
    /// Bumped by each confirmation, so a repeated text is shown and announced again.
    var menuFeedbackSerial: Int { menuFeedbackState.serial }

    /// Shows `text` as the result of the last action, ✓ or ⚠ by legacy's words (`ResultToastState.init(sentence:)`).
    func showMenuFeedback(_ text: String) { showToast(ResultToastState(sentence: text)) }

    /// Shows `text` with the ⚠: a failure legacy has no sentence for.
    func showFailure(_ text: String) { showToast(ResultToastState(text: text, isSuccess: false)) }

    /// Shows `toast` in the place of the one on screen and arms its timer.
    func showToast(_ toast: ResultToastState) {
        clearReplyConfirmation()
        menuFeedbackState.show(toast)
        let serial = menuFeedbackState.serial
        menuFeedbackTimer.arm(delay: ResultToastState.delay) { [weak self] in self?.clearMenuFeedback(serial: serial) }
    }

    /// Hides the confirmation `serial` stands for; a newer confirmation (same text, later serial) stays on screen.
    func clearMenuFeedback(serial: Int) {
        if menuFeedbackState.clear(serial: serial) { menuFeedbackTimer.cancel() }
    }
}
