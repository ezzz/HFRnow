import Foundation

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
    /// A load that starts clears the failure (legacy sets `errorMessage = nil`, `MessagesView.swift:3682`): `isLoading` hides it.
    init(error: ListLoadError?, isLoading: Bool, page: ReaderPage?, hasShownDocument: Bool) {
        if let error, !isLoading {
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
