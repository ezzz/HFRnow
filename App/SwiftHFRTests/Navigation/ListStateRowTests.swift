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

    @Test func aFailureIsALegacyErrorRowWhateverTheList() {
        #expect(rows(error: .offline, hasLoaded: false) == [.error("Erreur : Vérifie ta connexion puis réessaie.")])
        // The rows stay, the error sits above them, as legacy's `if let errorMessage` before the `ForEach`.
        #expect(rows(error: .timedOut, isEmpty: false) == [.error("Erreur : Réessaie dans un instant.")])
    }

    @Test func theEmptyRowNeedsNoFailure() {
        #expect(rows(error: .offline) == [.error("Erreur : Vérifie ta connexion puis réessaie.")])
    }

    @Test func aStateThatOwnsTheEmptyListHidesTheRow() {
        #expect(rows(emptyText: nil).isEmpty)
    }

    @Test func theLoadingRowComesBeforeTheErrorRow() {
        #expect(
            rows(error: .offline, isLoading: true, showsLoadingRow: true)
                == [.loading, .error("Erreur : Vérifie ta connexion puis réessaie.")]
        )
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

/// #1309: the profile and the reader keep legacy's strings (`UserProfileView.swift:569-590`, `MessagesView.swift:3358-3370`,
/// `:5199-5207`).
struct ScreenStateStyleTests {
    @Test func theProfileSaysWhatLegacySays() {
        #expect(ScreenStateStyle.profile.loadingText == "Chargement du profil...")
        #expect(ScreenStateStyle.profileFailureTitle == "Profil indisponible")
        #expect(ScreenStateStyle.profile.loadingSpacing == 12)
    }

    @Test func theReaderSaysWhatLegacySays() {
        #expect(ScreenStateStyle.reader.loadingText == "Chargement...")
        #expect(ScreenStateStyle.reader.loadingSpacing == 8)
        #expect(FailureAction.retry.title == "Réessayer")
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
        #expect(ReaderOverlay(error: nil, page: nil, hasShownDocument: false) == .loading)
    }

    @Test func aFailureWinsOverALoadAndOverAShownPage() {
        #expect(ReaderOverlay(error: .offline, page: nil, hasShownDocument: false) == .failed(.offline))
        #expect(ReaderOverlay(error: .timedOut, page: page(), hasShownDocument: true) == .failed(.timedOut))
    }

    @Test func aPageThatIsNotDrawnYetSpinsNeverForever() {
        #expect(ReaderOverlay(error: nil, page: page(withMessage: true), hasShownDocument: false) == .loading)
        #expect(ReaderOverlay(error: nil, page: page(withMessage: true), hasShownDocument: true) == .none)
    }

    @Test func aPageWithoutMessageSaysSo() {
        #expect(ReaderOverlay(error: nil, page: page(), hasShownDocument: true) == .emptyPage(notice: nil))
    }
}
