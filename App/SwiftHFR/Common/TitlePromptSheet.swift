import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (MessagePopupPromptSheet `:453-530`) @ 87fe0d1c. Differences: a typed title is
// not thrown away without asking (#1169).
/// Legacy's one-field prompt sheet: a question, a title field, « Annuler » and « Créer ». « Bookmark » and « AQ » share it
/// (#1541). `problem` says why the title cannot be used: nil when it can, empty text when nothing is to be said (a blank
/// title), a sentence shown under the field otherwise; « Créer » is off while it is non-nil.
struct TitlePromptSheet: View {
    let navigationTitle: String
    let question: String
    let placeholder: String
    /// The question asked when « Annuler » or a swipe would drop a typed title.
    let discardTitle: String
    let problem: (String) -> String?
    let create: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var title = ""
    @State private var isAskingDiscard = false

    /// Whether « Créer » is off for `title`.
    static func isCreateDisabled(_ title: String, problem: (String) -> String?) -> Bool { problem(title) != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ThemedRows {
                        Text(question).scaledFont(.callout).foregroundStyle(.secondary)
                        TextField(placeholder, text: $title)
                            .textInputAutocapitalization(.sentences)
                            .focused($focused)
                            .submitLabel(.done)
                            .onSubmit(submit)
                    }
                } footer: {
                    Group {
                        // Said before « Créer », so the title is never lost to a refused write (LOT-062).
                        if let text = problem(title), !text.isEmpty { Text(text) }
                    }.themedSectionHeader()
                }
            }
            .themedListScreen()
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { if DiscardConfirmation.hasText(title) { isAskingDiscard = true } else { dismiss() } }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Créer", action: submit).disabled(Self.isCreateDisabled(title, problem: problem))
                }
            }
            .task { focused = true }
        }
        .discardConfirmation(discardTitle, hasChanges: DiscardConfirmation.hasText(title), isAsking: $isAskingDiscard) { dismiss() }
    }

    private func submit() {
        guard !Self.isCreateDisabled(title, problem: problem) else { return }
        create(title)
    }
}
