import SwiftUI

// Moved out of TopicReaderView.swift, which reached SwiftLint's `file_length` with the reader chrome of group R (#924).
/// What the reader puts over its web view (#1309). Legacy's reader has two: « Chargement... » while the topic loads
/// (`MessagesView.swift:3358-3370` @ 87fe0d1c) and, whatever the page on screen, « Erreur : … » with « Réessayer » in place of the
/// web view when a load failed (`:5198-5207`); no banner over a kept page.
enum ReaderOverlay: Equatable {
    case failed(ListLoadError)
    case loading
    /// A page without a message: HFR's notice, or none.
    case emptyPage(notice: String?)
    case none

    /// `page` is nil until one is read; `hasShownDocument` says the web view drew it (issue #566: a retry, never an endless spinner).
    init(error: ListLoadError?, page: ReaderPage?, hasShownDocument: Bool) {
        if let error {
            self = .failed(error)
        } else if let page {
            if page.messages.isEmpty {
                self = .emptyPage(notice: page.notice)
            } else {
                self = hasShownDocument ? .none : .loading
            }
        } else {
            self = .loading
        }
    }
}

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
        switch ReaderOverlay(error: model.error, page: model.page, hasShownDocument: model.hasShownDocument) {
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

/// A screen whose message menus confirm their actions with a short text: the reader and the filtered posts (LOT-159).
/// The model owns the timer (`menuFeedbackTimer`), so a covered or rebuilt view cannot leave the text up or cut it short (#1541).
@MainActor
protocol MenuFeedbackShowing: AnyObject {
    /// The confirmation on screen (nil text when none) and the count that tells a repeated text apart.
    var menuFeedbackState: MenuFeedbackState { get set }
    /// Clears the confirmation after `MenuFeedbackState.delay`, never under VoiceOver.
    var menuFeedbackTimer: ConfirmationAutoDismiss { get }
}

extension MenuFeedbackShowing {
    /// The confirmation on screen, nil when none.
    var menuFeedback: String? { menuFeedbackState.text }
    /// Bumped by each confirmation, so a repeated text is shown and announced again.
    var menuFeedbackSerial: Int { menuFeedbackState.serial }

    /// Shows `text` as the confirmation of the last action and arms its timer.
    func showMenuFeedback(_ text: String) {
        menuFeedbackState.show(text)
        let serial = menuFeedbackState.serial
        menuFeedbackTimer.arm(delay: MenuFeedbackState.delay) { [weak self] in self?.clearMenuFeedback(serial: serial) }
    }

    /// Hides the confirmation `serial` stands for; a newer confirmation (same text, later serial) stays on screen.
    func clearMenuFeedback(serial: Int) {
        if menuFeedbackState.clear(serial: serial) { menuFeedbackTimer.cancel() }
    }
}

extension TopicReaderModel: MenuFeedbackShowing {}

/// The confirmation of the last message-menu action; under VoiceOver it stays until a tap or « Fermer ».
struct ReaderMenuFeedbackBanner: View {
    let model: any MenuFeedbackShowing

    var body: some View {
        if let feedback = model.menuFeedback {
            ToastCapsule(text: feedback) { model.clearMenuFeedback(serial: model.menuFeedbackSerial) }
                .padding(.bottom, 8)
        }
    }
}
