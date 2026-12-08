import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (searchBarRow :2180-2235) @ 87fe0d1c. Differences: the field is system glass, as the GIF
// panel's (#856); no search button (the keyboard's « Rechercher » submits); « Tous les mots clés » is on by default (#1684).
/// The bottom bar of the smiley picker (#1692, operator 2026-12-07): the too-short hint, the field, and « Tous les mots clés » under
/// it, so with the keyboard up the switch sits between the field and the keyboard. A way back to the catalogue sits before the field
/// while the results show.
struct SmileySearchBar: View {
    @Bindable var search: SmileySearchModel
    @Binding var requireAll: Bool
    /// Sends the search (the keyboard's « Rechercher »).
    let submit: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let hint = search.tooShortHint {
                Text(hint).font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                if search.isSearching {
                    Button { focused = false; search.clear() } label: {
                        Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                    }
                    .accessibilityLabel("Retour aux smileys")
                }
                field
            }
            Toggle("Tous les mots clés", isOn: $requireAll).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    /// The field, system glass as the GIF panel's (#856), with the clear button it shares.
    private var field: some View {
        HStack(spacing: GifSearchClearButton.spacing) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Rechercher un smiley…", text: $search.text)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit(submit)
            if !search.text.isEmpty {
                GifSearchClearButton { search.text = ""; Task { await search.refreshSuggestions() } }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .glassEffect(.regular, in: .capsule)
    }
}
