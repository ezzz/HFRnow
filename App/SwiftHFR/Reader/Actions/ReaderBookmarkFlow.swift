import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (MessagePopupPromptSheet `:453-530`, the bookmark sheet `:5475-5496`) @ 87fe0d1c.
// Differences: the consent question of an account that never chose (ADR 0013 §7); the sheet closes at once and the reader's
// banner says how the creation went (the write is local first, GAP-183). GAP-068.
/// The questions of « Bookmark » (LOT-132): the consent alert, then the title sheet. Nothing shows without a model.
struct ReaderBookmarkFlow: ViewModifier {
    let bookmarks: BookmarkActionModel?

    func body(content: Content) -> some View {
        content
            .alert(AlertTitles.mpStorageQuestion, isPresented: consentShown, presenting: bookmarks?.pendingConsent) { draft in
                // The draft comes from the alert: SwiftUI clears the presenting state before the button runs (LOT-087).
                Button("Activer") { Task { await bookmarks?.answerConsent(true, for: draft) } }
                Button("Annuler", role: .cancel) { Task { await bookmarks?.answerConsent(false, for: draft) } }
            } message: { _ in
                Text(BookmarkActionModel.consentQuestion)
            }
            .sheet(item: promptShown) { draft in
                TitlePromptSheet(
                    navigationTitle: "Bookmark", question: "Créer un bookmark sur le post de \(draft.author) ?",
                    placeholder: "Ajoutez un titre", discardTitle: "Abandonner ce bookmark ?",
                    // Said under the field: the emoji the storage cannot keep (LOT-062).
                    problem: BookmarkActionModel.titleProblem,
                    create: { title in Task { await bookmarks?.create(draft, title: title) } }
                )
                .presentationDetents([.medium])
            }
    }

    private var consentShown: Binding<Bool> {
        Binding(get: { bookmarks?.pendingConsent != nil }, set: { if !$0 { bookmarks?.pendingConsent = nil } })
    }

    private var promptShown: Binding<BookmarkActionModel.Draft?> {
        Binding(get: { bookmarks?.prompt }, set: { bookmarks?.prompt = $0 })
    }
}
