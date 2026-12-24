import SwiftUI

// Port of HFRswift/Swift/TopicSearchSheetView.swift (TopicSearchSheetView) @ 2440d79, « Effacer » in each field @ 87fe0d1c (:95-130,
// #1703). Differences: see `TopicSearchModel`.
/// The in-topic search sheet: a word, an author, each with its « Effacer » once filled, HFR's answer as a message below them.
struct TopicSearchSheet: View {
    let model: TopicSearchModel
    /// Hands the match and its query over and closes the sheet; the reader follows it once the sheet is gone.
    let open: (ReaderTarget, TopicSearchCriteria) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focus: Field?

    private enum Field { case word, author }

    var body: some View {
        @Bindable var model = model
        ThemedNavigationStack {
            Form {
                ThemedSection {
                    ClearableRow(text: $model.word) {
                        TextField("Mot-clé", text: $model.word)
                            .focused($focus, equals: .word)
                            .submitLabel(.next)
                            .onSubmit { focus = .author }
                    }
                    ClearableRow(text: $model.author) {
                        TextField("Pseudo", text: $model.author)
                            .focused($focus, equals: .author)
                            .submitLabel(.search)
                            .onSubmit(submit)
                    }
                } footer: {
                    Text("Renseignez un mot-clé, un pseudo, ou les deux.")
                }
                if case .failed(let message) = model.state {
                    Section {
                        ThemedRows {
                            Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.red).font(.footnote)
                        }
                    }
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .disabled(model.state == .searching)
            .overlay {
                if model.state == .searching {
                    ProgressView("Recherche en cours…").padding(24)
                        .floatingCard(.glass, in: FloatingCard.searchPanelShape)
                }
            }
            .navigationTitle("Rechercher")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // Cancel first: `onDisappear` runs after the dismissal, when a late answer could already be on its way.
                    Button("Annuler") {
                        model.cancel()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: submit) { Label("Rechercher", systemImage: "magnifyingglass") }.disabled(!model.canSubmit)
                }
            }
            .onAppear { focus = model.opensOnAuthor ? .author : .word }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        // A swipe down clears the sheet's item at once but `onDisappear` comes after the animation: no dismissal while a
        // search runs, so a late answer never opens a reader behind the user's back ("Annuler" still cancels).
        .interactiveDismissDisabled(model.state == .searching)
        .onDisappear { model.cancel() }
    }

    private func submit() {
        // The fields are disabled while it runs: what was sent is what is kept.
        let criteria = model.criteria
        Task {
            guard let target = await model.submit() else { return }
            open(target, criteria)
            dismiss()
        }
    }
}

/// A field with its « Effacer » button while it holds text.
private struct ClearableRow<Field: View>: View {
    @Binding var text: String
    @ViewBuilder let field: Field

    var body: some View {
        HStack(spacing: GifSearchClearButton.spacing) {
            field
            if !text.isEmpty { GifSearchClearButton { text = "" } }
        }
    }
}
