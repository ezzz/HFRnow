@testable import SwiftHFR
import Testing

/// #1309: a list says its failure and its emptiness as legacy's rows (`MainWindow.swift:160-169` @ 87fe0d1c), never full-screen.
struct ListStateRowTests {
    private func rows(
        error: ListLoadError? = nil, isLoading: Bool = false, hasLoaded: Bool = true, isEmpty: Bool = true,
        emptyText: String? = "Aucun topic", showsLoadingRow: Bool = false
    ) -> [ListStateRow] {
        ListStateRow.rows(
            error: error, isLoading: isLoading, hasLoaded: hasLoaded, isEmpty: isEmpty, emptyText: emptyText,
            showsLoadingRow: showsLoadingRow
        )
    }

    @Test func anEmptyLoadedListSaysSo() {
        #expect(rows() == [.empty("Aucun topic")])
    }

    @Test func aListWithRowsSaysNothing() {
        #expect(rows(isEmpty: false).isEmpty)
    }

    @Test func nothingIsSaidBeforeTheFirstLoadEnds() {
        #expect(rows(hasLoaded: false).isEmpty)
    }

    @Test func aRunningLoadShowsNoRowButAlertesQualitaysSpinner() {
        #expect(rows(isLoading: true).isEmpty)
        #expect(rows(isLoading: true, hasLoaded: false, showsLoadingRow: true) == [.loading])
        // Legacy's spinner row is for an empty list only (`viewModel.isLoading && viewModel.items.isEmpty`, `AQPlusView.swift:381`).
        #expect(rows(isLoading: true, isEmpty: false, showsLoadingRow: true).isEmpty)
    }

    @Test func aLoadThatStartsClearsTheErrorRow() {
        // Legacy sets `errorMessage = nil` at the start of every load; `ContentLoader` keeps the error until one succeeds.
        #expect(rows(error: .offline, isLoading: true).isEmpty)
        #expect(rows(error: .offline, isLoading: true, hasLoaded: false, showsLoadingRow: true) == [.loading])
    }

    @Test func aFailureIsALegacyErrorRowWhateverTheList() {
        #expect(rows(error: .offline, hasLoaded: false) == [.error("Erreur : Vérifiez votre connexion puis réessayez.")])
        // The rows stay, the error sits above them, as legacy's `if let errorMessage` before the `ForEach`.
        #expect(rows(error: .timedOut, isEmpty: false) == [.error("Erreur : Réessayez dans un instant.")])
    }

    @Test func aStateThatOwnsTheEmptyListHidesTheRow() {
        #expect(rows(emptyText: nil).isEmpty)
    }

    @Test func theLoadingRowComesBeforeTheErrorRow() {
        // Alertes Qualitay's order (`AQPlusView.swift:381-395`); a string error is not cleared by a running load.
        let rows = ListStateRow.rows(
            errorMessage: "Boom", isLoading: true, hasLoaded: false, isEmpty: true, emptyText: "Aucune AQ", showsLoadingRow: true
        )
        #expect(rows == [.loading, .error("Erreur : Boom")])
    }

    /// Bookmarks tests `bookmarks.isEmpty` alone (`BookmarksPlusView.swift:185`): the empty row stays beside the error.
    @Test func bookmarksShowTheEmptyRowBesideTheError() {
        let rows = ListStateRow.rows(
            errorMessage: "Synchronisation impossible.", isLoading: false, hasLoaded: true, isEmpty: true,
            emptyText: "Aucun bookmark", emptyBesideError: true
        )
        #expect(rows == [.error("Erreur : Synchronisation impossible."), .empty("Aucun bookmark")])
    }

    @Test func theErrorSentenceIsLegacys() {
        #expect(ListStateRow.errorText("Boom") == "Erreur : Boom")
    }
}

/// #1309: legacy's reader shows its failure in place of the page, whatever the page on screen.
struct ReaderOverlayTests {
    private func page(withMessage: Bool = false) -> ReaderPage {
        withMessage
            ? quotablePage(numbers: [100])
            : ReaderPage(topicID: nil, title: "Sujet", currentPage: 1, maxPage: 1, messages: [])
    }

    @Test func theFirstLoadSpins() {
        #expect(ReaderOverlay(error: nil, isLoading: false, page: nil, hasShownDocument: false) == .loading)
    }

    @Test func aFailureWinsOverALoadAndOverAShownPage() {
        #expect(ReaderOverlay(error: .offline, isLoading: false, page: nil, hasShownDocument: false) == .failed(.offline))
        #expect(ReaderOverlay(error: .timedOut, isLoading: false, page: page(), hasShownDocument: true) == .failed(.timedOut))
    }

    /// #2030: a load that expired says so in legacy's words (`MessagesView.swift:3688` @ 87fe0d1c), in « vous ».
    @Test func anExpiredLoadHasLegacysSentence() {
        #expect(ScreenStateStyle.readerFailureText(.timedOut) == "Erreur : Le chargement du topic a expiré. Réessayez.")
        #expect(ScreenStateStyle.readerFailureText(.offline) == "Erreur : Vérifiez votre connexion puis réessayez.")
    }

    @Test func aRetryClearsTheFailure() {
        // No page: « Chargement... »; a kept page: the page again (legacy sets `errorMessage = nil`, `MessagesView.swift:3682`).
        #expect(ReaderOverlay(error: .offline, isLoading: true, page: nil, hasShownDocument: false) == .loading)
        #expect(ReaderOverlay(error: .offline, isLoading: true, page: page(withMessage: true), hasShownDocument: true) == .none)
    }

    @Test func aPageThatIsNotDrawnYetSpinsNeverForever() {
        #expect(ReaderOverlay(error: nil, isLoading: false, page: page(withMessage: true), hasShownDocument: false) == .loading)
        #expect(ReaderOverlay(error: nil, isLoading: false, page: page(withMessage: true), hasShownDocument: true) == .none)
    }

    @Test func aPageWithoutMessageSaysSo() {
        #expect(ReaderOverlay(error: nil, isLoading: false, page: page(), hasShownDocument: true) == .emptyPage(notice: nil))
    }
}
