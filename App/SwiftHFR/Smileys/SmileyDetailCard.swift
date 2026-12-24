import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (the dimmed panel, `:2106-2142`, `:2146`; FavoriteSmileyDetailView, `:2458-2615`) @ 87fe0d1c
// (#545); the favourite button is off for a forum favourite, as legacy (`:2119`, `:2540-2541`, #2055).
/// The card of the smiley the panel shows, over the panel dimmed behind it; a tap beside the card closes it.
struct SmileyDetailLayer: View {
    let model: SmileyPickerModel
    let requireAll: Bool

    var body: some View {
        ZStack {
            if let smiley = model.presented {
                Button { model.presented = nil } label: { Color.black.opacity(0.22).ignoresSafeArea().contentShape(.rect) }
                    .buttonStyle(.plain)
                    .accessibilityHidden(true) // « Fermer » is on the card
                SmileyDetailCard(model: model, smiley: smiley, requireAll: requireAll)
                    .padding(.horizontal, 28)
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                    .accessibilityAddTraits(.isModal)
                    .accessibilityAction(.escape) { model.presented = nil }
            }
        }
        .animation(.easeInOut(duration: 0.18), value: model.presented)
    }
}

/// The detail of a smiley (favourite or search result): preview, code, insert, add or remove, and the wiki keywords.
struct SmileyDetailCard: View {
    let model: SmileyPickerModel
    let smiley: PickerSmiley
    let requireAll: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Spacer()
                Button { model.presented = nil } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.bold())
                        .frame(width: 26, height: 26)
                        .foregroundStyle(.secondary)
                        .background(Color(uiColor: .tertiarySystemFill).opacity(0.9), in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fermer")
            }
            VStack(spacing: 12) {
                SmileyThumbnailView(url: smiley.imageURL, contentMode: .scaleAspectFit)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 132, maxHeight: 132)
                    .background(Color(uiColor: .tertiarySystemBackground), in: .rect(cornerRadius: 14))
                    .accessibilityHidden(true)
                Text(smiley.code).font(.title3.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity)
            }
            VStack(spacing: 10) {
                Button { model.insertPresented() } label: {
                    Label("Insérer", systemImage: "text.insert").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                Button { Task { await model.setFavorite(smiley, !isFavorite) } } label: {
                    Label(isFavorite ? "Retirer des favoris" : "Ajouter aux favoris", systemImage: isFavorite ? "star.slash" : "star")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .disabled(!model.allowsFavoriteToggle(smiley))
                .opacity(model.allowsFavoriteToggle(smiley) ? 1 : 0.45)
            }
            if let search = model.search { SmileyDetailKeywords(model: model, state: search.keywords, requireAll: requireAll) }
        }
        .padding(14)
        .frame(maxWidth: 340)
        .background { Color.clear.glassEffect(.regular, in: .rect(cornerRadius: 24)) }
        .clipShape(.rect(cornerRadius: 24))
        .shadow(color: .black.opacity(0.18), radius: 18, y: 10)
        .task(id: smiley.code) { await model.search?.loadKeywords(for: smiley.code) }
        .onDisappear { model.search?.resetKeywords() }
    }

    private var isFavorite: Bool { model.isFavorite(smiley) }
}

/// The card's « Mots clés » box: loading, the reason of a failure, or chips that search their word; nothing without keywords.
private struct SmileyDetailKeywords: View {
    let model: SmileyPickerModel
    let state: SmileySearchModel.Keywords
    let requireAll: Bool

    var body: some View {
        switch state {
        case .idle, .loaded([]):
            EmptyView()
        case .loading, .failed, .loaded:
            VStack(alignment: .leading, spacing: 8) {
                Text("Mots clés").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                switch state {
                case .idle:
                    EmptyView()
                case .loading:
                    ProgressView("Chargement des mots clés…").font(.footnote)
                case .failed(let reason):
                    Text(reason).font(.footnote).foregroundStyle(.secondary)
                case .loaded(let words):
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(words, id: \.self) { word in
                                Button(word) { model.searchKeyword(word, requireAll: requireAll) }
                                    .buttonStyle(.plain)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .smileyChip()
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .tertiarySystemFill).opacity(0.7), in: .rect(cornerRadius: 12))
        }
    }
}
