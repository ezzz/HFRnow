import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (searchBarRow :2180-2235) @ 87fe0d1c. The field and the way back are legacy's
// glass (#545). Differences: no search button (the keyboard's « Rechercher » submits); « Tous les mots clés » is on by default (#1684).
/// The bottom bar of the smiley picker (#1692, operator 2026-12-07): the too-short hint, the field, and « Tous les mots clés » under
/// it, so with the keyboard up the switch sits between the field and the keyboard. A way back to the catalogue sits before the field
/// while the results show.
struct SmileySearchBar: View {
    @Bindable var search: SmileySearchModel
    @Binding var requireAll: Bool
    /// The field's focus, owned by the picker.
    var focused: FocusState<Bool>.Binding
    /// Sends the search (the keyboard's « Rechercher »).
    let submit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let hint = search.tooShortHint {
                Text(hint).font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                if search.isSearching {
                    Button { focused.wrappedValue = false; search.clear() } label: {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .frame(minWidth: 18, minHeight: 18)
                            .padding(8)
                    }
                    .buttonBorderShape(.circle)
                    .buttonStyle(.glass)
                    .accessibilityLabel("Retour aux smileys")
                }
                field
            }
            Toggle("Tous les mots clés", isOn: $requireAll).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    /// The field: legacy's glass rectangle (`smileySearchFieldStyle`, `AnswerView.swift:1763-1765, 2212-2213` @ 87fe0d1c), the GIF
    /// panel's padding and clear button (`GifPickerView.searchBar`, #856), plus a magnifier and the same drop of the focus on submit;
    /// the GIF field is disabled while idle, this one never is.
    private var field: some View {
        HStack(spacing: GifSearchClearButton.spacing) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Rechercher un smiley…", text: $search.text)
                .focused(focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit { focused.wrappedValue = false; submit() }
            if !search.text.isEmpty {
                // The picker's `onChange(of: text)` refreshes the suggestions and drops an emptied search.
                GifSearchClearButton { search.text = "" }
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .glassEffect(.regular, in: .rect(cornerRadius: 10))
    }
}
