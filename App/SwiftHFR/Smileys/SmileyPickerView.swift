import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (CombinedSmileyPickerView, FavoriteSmileyDetailView) @ 2440d79. Differences: see the
// doc comment and the specs LOT-104 (GAP-087) and LOT-105 (GAP-088) in docs/lots/.
// LOT-185: the notice capsule is glass (GAP-221).
// #1684, #1692, #2055 (operator; reverses #600's field in the navigation bar and its long press): the search bar is legacy's, at the
// bottom (`AnswerView.swift:2154-2240` @ 87fe0d1c), a glass field in a `safeAreaBar` with the suggestions above it and « Tous les
// mots clés » under it, off by default (`SmileySearchOptions`); the sections are legacy's three (`:2342-2378`).
/// The smiley panel of the reply sheet (legacy `CombinedSmileyPickerView`, `HFRswift/Swift/AnswerView.swift:1051` @ 2440d79).
///
/// Section collapse states keep legacy's `@AppStorage` keys. A smiley's detail is legacy's glass card over the dimmed panel
/// (`SmileyDetailCard`, #545; pushed from #1177 to then).
struct SmileyPickerView: View {
    let model: SmileyPickerModel
    /// Called with the code to insert, right before the panel closes.
    let onInsert: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("AnswerView.smileys.basic.expanded") private var basicExpanded = true
    @AppStorage("AnswerView.smileys.forumFavorites.expanded") private var forumExpanded = true
    @AppStorage("AnswerView.smileys.appFavorites.expanded") private var favoritesExpanded = true
    @AppStorage(SmileySearchOptions.allKeywordsKey) private var requireAll = SmileySearchOptions.allKeywordsDefault
    /// Where the panel is scrolled: back to the top with each outcome of a search (legacy `:2098-2102`).
    @State private var position = ScrollPosition(edge: .top)
    /// The field's focus, owned here so a history chip can drop the keyboard as legacy's `performSearch` does (#1684).
    @FocusState private var searchFocused: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    /// The cells' colours and edge (#1683).
    private var cellLook: SmileyCellLook { .resolve(contrast: contrast) }

    private let basicColumns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
    private let favoriteColumns = [GridItem(.adaptive(minimum: 78, maximum: 90), spacing: 4)]

    var body: some View {
        ThemedNavigationStack {
            ScrollView {
                if let search = model.search, search.isShowingResults {
                    searchResults(search)
                } else {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        ForEach(model.sections) { section in
                            self.section(section.title, count: section.smileys.count, expanded: expanded(section.kind)) {
                                sectionBody(section)
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 10)
                }
            }
            .scrollPosition($position)
            // The field and its option stay on screen, as legacy's (#1692): the keyboard pushes the bar up.
            .safeAreaBar(edge: .bottom, spacing: 0) {
                if let search = model.search {
                    SmileySearchBar(search: search, requireAll: $requireAll, focused: $searchFocused)
                }
            }
            .navigationTitle("Smileys")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SheetCloseToolbarItem { dismiss() }
            }
            .overlay(alignment: .top) { noticeBanner }
        }
        .allowsHitTesting(model.presented == nil)
        .accessibilityHidden(model.presented != nil)
        .overlay { SmileyDetailLayer(model: model, requireAll: requireAll) }
        .glassSheetBackground()
        .presentationDetents([.large])
        .task { await model.loadFavorites() }
        .task { await model.loadForum() }
        .task { await model.search?.refreshSuggestions() }
        .onChange(of: model.search?.text) { Task { await model.search?.refreshSuggestions() } }
        .onChange(of: model.search?.outcomeSerial) {
            withAnimation(.easeOut(duration: 0.18)) { position.scrollTo(edge: .top) }
        }
        .onDisappear { model.search?.stop() }
        .task(id: model.noticeSerial) {
            guard let notice = model.notice else { return }
            AccessibilityNotification.Announcement(notice).post()
        }
        .onChange(of: model.chosen) { _, chosen in
            guard let chosen else { return }
            onInsert(chosen.code)
            dismiss()
        }
    }

    @ViewBuilder
    private var noticeBanner: some View {
        if let notice = model.notice {
            ToastCapsule(text: notice) { model.clearNotice() }
                .padding(.top, 8)
        }
    }

    // MARK: Search (LOT-105)

    @ViewBuilder
    private func searchResults(_ search: SmileySearchModel) -> some View {
        switch search.phase {
        case .results(let smileys):
            grid(smileys, columns: favoriteColumns, compact: false) { model.tap(result: $0) }.padding(8)
        case .empty:
            searchMessage("Aucun smiley trouvé", detail: "Essayez avec un autre mot-clé.", icon: "questionmark.bubble", search: search)
        case .failed(let reason):
            searchMessage("Recherche impossible", detail: reason, icon: "wifi.exclamationmark", search: search)
        case .library:
            EmptyView()
        }
    }

    private func searchMessage(_ title: String, detail: String, icon: String, search: SmileySearchModel) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon).font(.largeTitle).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(title).font(.headline).foregroundStyle(.secondary)
            Text(detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Retour aux smileys") { searchFocused = false; search.clear() }.font(.subheadline)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.top, 70)
    }

    private func expanded(_ kind: PickerSectionKind) -> Binding<Bool> {
        switch kind {
        case .basic: $basicExpanded
        case .forum: $forumExpanded
        case .appFavorites: $favoritesExpanded
        }
    }

    @ViewBuilder
    private func sectionBody(_ section: PickerSection) -> some View {
        switch section.state {
        case .smileys:
            switch section.kind {
            case .basic: grid(section.smileys, columns: basicColumns, compact: true) { model.tap(basic: $0) }
            case .forum: grid(section.smileys, columns: favoriteColumns, compact: false) { model.tap(forum: $0) }
            case .appFavorites: grid(section.smileys, columns: favoriteColumns, compact: false) { model.tap(favorite: $0) }
            }
        case .loading:
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 12)
        case .empty(let text):
            Text(text).font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 4)
        case .failed(let text):
            VStack(alignment: .leading, spacing: 8) {
                Text(text).font(.subheadline).foregroundStyle(.secondary)
                failureAction(section.kind).font(.subheadline)
            }
            .padding(.horizontal, 4)
        }
    }

    /// What a failed section offers: a retry for what the forum serves, the way out of an unreadable store (#1182).
    @ViewBuilder
    private func failureAction(_ kind: PickerSectionKind) -> some View {
        switch kind {
        case .forum: Button("Réessayer") { Task { await model.retryForum() } }
        case .appFavorites:
            if model.favoritesAreUnreadable {
                UnreadableDataRecoveryButton(content: "les smileys favoris") { await model.discardUnreadableFavorites() }
            }
        case .basic: EmptyView()
        }
    }

    private func section<Content: View>(
        _ title: String, count: Int, expanded: Binding<Bool>, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { expanded.wrappedValue.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: expanded.wrappedValue ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.bold)).foregroundStyle(.secondary).accessibilityHidden(true)
                    Text(title).font(.headline).foregroundStyle(.primary)
                    Spacer()
                    Text("\(count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded.wrappedValue ? "Développé" : "Réduit")
            if expanded.wrappedValue { content() }
        }
    }

    private func grid(
        _ smileys: [PickerSmiley], columns: [GridItem], compact: Bool, action: @escaping (PickerSmiley) -> Void
    ) -> some View {
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(smileys) { smiley in
                Button { searchFocused = false; action(smiley) } label: { SmileyCell(smiley: smiley, compact: compact, look: cellLook) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(smiley.code)
            }
        }
    }
}

/// One grid cell (legacy `SmileyGridCell`, `AnswerView.swift:1634`), on the look's card colour, not on a grey `.quaternary` (#1683).
private struct SmileyCell: View {
    let smiley: PickerSmiley
    let compact: Bool
    let look: SmileyCellLook

    @State private var hasImage = false

    var body: some View {
        // The code shows until the image is there (offline, slow, refused): the tiles stay tellable apart.
        SmileyThumbnailView(url: smiley.imageURL, hasImage: $hasImage)
            .overlay { if !hasImage { Text(smiley.code).font(.caption2).foregroundStyle(.secondary).minimumScaleFactor(0.5).lineLimit(1) } }
            .frame(width: compact ? 40 : 70, height: compact ? 32 : 50)
            .frame(maxWidth: .infinity, minHeight: compact ? 40 : 58)
            .background(Color(uiColor: look.fill), in: .rect(cornerRadius: compact ? 7 : 8))
            .overlay {
                if let edge = look.edge {
                    RoundedRectangle(cornerRadius: compact ? 7 : 8).strokeBorder(Color(uiColor: edge), lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
    }
}
