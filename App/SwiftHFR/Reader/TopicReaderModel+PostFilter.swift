import HFRModels
import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (the filter mode's bottom bar and alert, :5610-5626, :5725-5729) @ 87fe0d1c. Differences:
// where the iPhone Duo lays the bars in its side column the button is its symbol alone, a text item having no room there (#1419).
extension TopicReaderModel {
    /// « Résultats suivants »: the next batch takes the place of the page, at its top; with none left the toast says so.
    func showNextFilteredPosts() async {
        guard let postFilter, !suspendsPageInteractions else { return }
        switch await postFilter.advance() {
        case .batch: await showFilteredBatch()
        case .nothingLeft: showMenuFeedback("Aucun autre post trouvé")
        case .none: break
        }
    }
}

/// « Résultats suivants », the one control of the bottom bar in the filter mode; « Filtrage... » while it reads pages, greyed once the
/// topic is finished.
struct FilteredPostsNextButton: View {
    let model: TopicReaderModel
    let filter: ReaderPostFilter
    /// In the Duo's side column: the symbol alone.
    let isInRail: Bool

    /// The button's words and symbol.
    static func label(isAdvancing: Bool) -> (title: String, symbol: String) {
        isAdvancing ? ("Filtrage...", "hourglass") : ("Résultats suivants", "arrow.forward")
    }

    var body: some View {
        let label = Self.label(isAdvancing: filter.isAdvancing)
        let button = Button(label.title, systemImage: label.symbol) { Task { await model.showNextFilteredPosts() } }
            .readerProminent(true)
            .disabled(!filter.canAdvance || model.suspendsPageInteractions)
        if isInRail {
            button.labelStyle(.iconOnly)
        } else {
            button.labelStyle(.titleAndIcon)
        }
    }
}

/// The alert « Filtre impossible » of a failed « Résultats suivants ».
struct ReaderPostFilterAlert: ViewModifier {
    let filter: ReaderPostFilter?

    func body(content: Content) -> some View {
        content.alert(
            "Filtre impossible",
            isPresented: Binding(get: { filter?.errorMessage != nil }, set: { if !$0 { filter?.dismissError() } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(filter?.errorMessage ?? "Erreur inconnue.")
        }
    }
}

/// A page already read, given to the reader's load as if it had just been fetched: the filter's batch.
struct ReadyTopicPage: TopicPageSource {
    let page: ReaderPage

    func page(for target: ReaderTarget) async throws(ListLoadError) -> ReaderPage { page }
}
