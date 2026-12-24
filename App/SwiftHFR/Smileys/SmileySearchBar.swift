import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (suggestionChipsRow, searchBarRow, `:2154-2243`) @ 87fe0d1c (#545, #2055). Difference: the
// bar is a system bottom bar (`safeAreaBar`), where legacy draws a divider and lays the suggestions over the list.
/// The bottom bar of the smiley picker: the suggested searches over the catalogue, the field with its magnifier button, and « Tous les
/// mots clés » under it, so with the keyboard up the switch sits between the field and the keyboard. A way back to the catalogue sits
/// before the field while the results show.
struct SmileySearchBar: View {
    @Bindable var search: SmileySearchModel
    @Binding var requireAll: Bool
    /// The field's focus, owned by the picker.
    var focused: FocusState<Bool>.Binding

    var body: some View {
        VStack(spacing: 8) {
            if !search.isShowingResults, !search.suggestions.isEmpty { suggestionChips }
            HStack(spacing: 8) {
                if search.isShowingResults {
                    circleButton("Retour aux smileys", symbol: "chevron.left") {
                        focused.wrappedValue = false
                        search.clear()
                    }
                }
                field
                if search.isLoading {
                    ProgressView().controlSize(.small).frame(width: 36, height: 36).accessibilityLabel("Recherche…")
                } else {
                    circleButton("Rechercher", symbol: "magnifyingglass") { submit() }
                        .disabled(!search.canSearch)
                        .opacity(search.canSearch ? 1 : 0.4)
                }
            }
            HStack {
                Text("Tous les mots clés").font(.footnote).foregroundStyle(.secondary).accessibilityHidden(true)
                Spacer(minLength: 8)
                Toggle("Tous les mots clés", isOn: $requireAll).labelsHidden().toggleStyle(.switch).scaleEffect(0.75)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    /// Searches the field's text, or `text`; under three characters nothing happens, as legacy.
    private func submit(_ text: String? = nil) {
        focused.wrappedValue = false
        search.submit(text, requireAll: requireAll)
    }

    /// The field: legacy's glass rectangle (`smileySearchFieldStyle`, `:1763-1765`), its « Effacer » the GIF panel's (#856), which
    /// empties the field and leaves the results.
    private var field: some View {
        HStack(spacing: GifSearchClearButton.spacing) {
            TextField("Rechercher un smiley…", text: $search.text)
                .focused(focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit { submit() }
            // The picker's `onChange(of: text)` refreshes the suggestions.
            if !search.text.isEmpty { GifSearchClearButton { search.text = "" } }
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .glassEffect(.regular, in: .rect(cornerRadius: 10))
    }

    /// A glass circle of the bar (`smileySearchButtonStyle`, `:1777-1779`).
    private func circleButton(_ label: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .frame(minWidth: 18, minHeight: 18)
                .padding(8)
        }
        .buttonBorderShape(.circle)
        .buttonStyle(.glass)
        .accessibilityLabel(label)
    }

    /// The searches already made that match the text, over the catalogue only (`:2154-2178`).
    private var suggestionChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(search.suggestions, id: \.text) { entry in
                    Button { submit(entry.text) } label: {
                        HStack(spacing: 4) {
                            Image(systemName: search.text.isEmpty ? "clock" : "magnifyingglass")
                                .font(.caption2).foregroundStyle(.secondary).accessibilityHidden(true)
                            Text(entry.text).font(.subheadline)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .smileyChip()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled() // the glass reaches past the chips, as legacy's row (`:2177`)
    }
}
