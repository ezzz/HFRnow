import SwiftUI

// Port of HFRswift/Swift/AnswerView.swift (CombinedSmileyPickerView, FavoriteSmileyDetailView) @ 2440d79. Differences: see the
// doc comment and the specs LOT-104 (GAP-087) and LOT-105 (GAP-088) in docs/lots/.
// LOT-185: the notice capsule is glass (GAP-221).
// #600: the forum favourites are a section, and any smiley has a favourite action in its context menu.
// #1684, #1692 (operator, 2026-12-07; reverses #600's field in the navigation bar): the search field is back at the bottom, as
// legacy (`AnswerView.swift:2231-2235` @ 87fe0d1c), a glass field in a `safeAreaBar` with « Tous les mots clés » under it, so the
// switch sits between the field and the keyboard. The switch is on by default (legacy: off), `SmileySearchOptions`.
/// The smiley panel of the reply sheet (legacy `CombinedSmileyPickerView`, `HFRswift/Swift/AnswerView.swift:1051` @ 2440d79).
///
/// Differences: the search field, history and keywords are LOT-105 (the field is a glass bar at the bottom, #1692);
/// section collapse states keep legacy's `@AppStorage` keys; the detail is pushed inside the panel instead of legacy's in-panel
/// card (same actions; it was a third sheet over the composer until #1177, with a swipe as the only way out). "Mes smileys"
/// (the member's own created smileys) is new (#414).
struct SmileyPickerView: View {
    @Bindable var model: SmileyPickerModel
    /// Called with the code to insert, right before the panel closes.
    let onInsert: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("AnswerView.smileys.basic.expanded") private var basicExpanded = true
    @AppStorage("AnswerView.smileys.forumFavorites.expanded") private var forumExpanded = true
    @AppStorage("AnswerView.smileys.own.expanded") private var ownExpanded = true
    @AppStorage("AnswerView.smileys.appFavorites.expanded") private var favoritesExpanded = true
    @AppStorage(SmileySearchOptions.allKeywordsKey) private var requireAll = SmileySearchOptions.allKeywordsDefault
    @FocusState private var searchFocused: Bool

    private let basicColumns = [GridItem(.adaptive(minimum: 44, maximum: 60), spacing: 4)]
    private let favoriteColumns = [GridItem(.adaptive(minimum: 78, maximum: 90), spacing: 4)]

    var body: some View {
        ThemedNavigationStack {
            ScrollView {
                if let search = model.search, search.isSearching {
                    searchResults(search)
                } else {
                    LazyVStack(alignment: .leading, spacing: 18) {
                        if let search = model.search, !search.suggestions.isEmpty { suggestionChips(search) }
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
            // The field and its option stay on screen, as legacy's (#1692): the keyboard pushes the bar up.
            .safeAreaBar(edge: .bottom, spacing: 0) {
                if let search = model.search { searchBar(search) }
            }
            .navigationTitle("Smileys")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SheetCloseToolbarItem { dismiss() }
            }
            .overlay(alignment: .top) { noticeBanner }
            // Pushed, not a third sheet over the composer (#1177; HIG › Sheets: one sheet at a time): the back button and
            // the title come with it.
            .navigationDestination(item: $model.presented) { smiley in
                SmileyDetailView(model: model, smiley: smiley, requireAll: requireAll)
                    .navigationTitle(smiley.code)
                    .navigationBarTitleDisplayMode(.inline)
                    .appScreenBackground()
                    // The favourite's notice (« Erreur :/ » included) shows over the detail too: the root's is covered.
                    .overlay(alignment: .top) { noticeBanner }
            }
        }
        .presentationDetents([.large])
        .task { await model.loadFavorites() }
        .task { await model.loadForum() }
        .task { await model.loadOwn() }
        .task { await model.search?.refreshSuggestions() }
        .onChange(of: model.search?.text) { _, text in
            // An emptied field is no search any more.
            if text?.isEmpty == true { model.search?.clear() }
            Task { await model.search?.refreshSuggestions() }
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
        case .loading:
            ProgressView("Recherche…").frame(maxWidth: .infinity).padding(.top, 80)
        case .empty:
            searchMessage("Aucun smiley trouvé", detail: "Essaie avec un autre mot-clé.", icon: "questionmark.bubble", search: search)
        case .tooShort:
            searchMessage(
                "Recherche trop courte",
                detail: "Saisis au moins \(SmileySearchModel.minimumLength) caractères pour lancer une recherche.",
                icon: "text.magnifyingglass", search: search
            )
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
            Button("Retour aux smileys") { search.clear() }.font(.subheadline)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.top, 70)
    }

    /// The search bar (legacy `searchBarRow`, `AnswerView.swift:2181-2235` @ 87fe0d1c): the too-short hint, the field (system glass,
    /// as the GIF panel's, #856) and « Tous les mots clés » under it. A way back to the catalogue sits before the field while the
    /// results show.
    private func searchBar(_ search: SmileySearchModel) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let hint = search.tooShortHint {
                Text(hint).font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                if search.isSearching {
                    Button { searchFocused = false; search.clear() } label: {
                        Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44).contentShape(.rect)
                    }
                    .accessibilityLabel("Retour aux smileys")
                }
                HStack(spacing: GifSearchClearButton.spacing) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField("Rechercher un smiley…", text: searchText)
                        .focused($searchFocused)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onSubmit { startSearch(search) }
                    if !search.text.isEmpty {
                        GifSearchClearButton { search.text = ""; Task { await search.refreshSuggestions() } }
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 9)
                .glassEffect(.regular, in: .capsule)
            }
            Toggle("Tous les mots clés", isOn: $requireAll).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    /// The field writes into the search model; without one (no account) there is no bar.
    private var searchText: Binding<String> {
        Binding(get: { model.search?.text ?? "" }, set: { model.search?.text = $0 })
    }

    private func expanded(_ kind: PickerSectionKind) -> Binding<Bool> {
        switch kind {
        case .basic: $basicExpanded
        case .forum: $forumExpanded
        case .own: $ownExpanded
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
            case .own: grid(section.smileys, columns: favoriteColumns, compact: false) { model.tap(own: $0) }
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
        case .own: Button("Réessayer") { Task { await model.retryOwn() } }
        case .appFavorites:
            if model.favoritesAreUnreadable {
                UnreadableDataRecoveryButton(content: "les smileys favoris") { await model.discardUnreadableFavorites() }
            }
        case .basic: EmptyView()
        }
    }

    private func startSearch(_ search: SmileySearchModel) {
        search.submit(requireAll: requireAll)
    }

    private func suggestionChips(_ search: SmileySearchModel) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(search.suggestions, id: \.text) { entry in
                    Button {
                        search.submit(entry.text, requireAll: requireAll)
                    } label: {
                        Label(entry.text, systemImage: search.text.isEmpty ? "clock" : "magnifyingglass")
                            .font(.subheadline)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(.quaternary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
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
                Button { action(smiley) } label: { SmileyCell(smiley: smiley, compact: compact) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(smiley.code)
                    .contextMenu {
                        Button(
                            model.isFavorite(smiley) ? "Retirer des favoris" : "Ajouter aux favoris",
                            systemImage: model.isFavorite(smiley) ? "star.slash" : "star"
                        ) { Task { await model.toggleFavorite(smiley) } }
                    }
            }
        }
    }
}

/// One grid cell (legacy `SmileyGridCell`, `AnswerView.swift:1634`).
private struct SmileyCell: View {
    let smiley: PickerSmiley
    let compact: Bool

    @State private var hasImage = false

    var body: some View {
        // The code shows until the image is there (offline, slow, refused): the tiles stay tellable apart.
        SmileyThumbnailView(url: smiley.imageURL, hasImage: $hasImage)
            .overlay { if !hasImage { Text(smiley.code).font(.caption2).foregroundStyle(.secondary).minimumScaleFactor(0.5).lineLimit(1) } }
            .frame(width: compact ? 40 : 70, height: compact ? 32 : 50)
            .frame(maxWidth: .infinity, minHeight: compact ? 40 : 58)
            .background(.quaternary, in: .rect(cornerRadius: compact ? 7 : 8))
            .contentShape(Rectangle())
    }
}

/// The detail of a smiley (favourite or search result): preview, code, insert, add or remove, and the wiki keywords
/// (legacy `FavoriteSmileyDetailView`, `AnswerView.swift:1473`).
private struct SmileyDetailView: View {
    let model: SmileyPickerModel
    let smiley: PickerSmiley
    let requireAll: Bool

    var body: some View {
        VStack(spacing: 16) {
            SmileyThumbnailView(url: smiley.imageURL, contentMode: .scaleAspectFit)
                .frame(height: 120)
                .accessibilityHidden(true)
            Text(smiley.code).font(.title3.monospaced()).textSelection(.enabled)
            Button("Insérer", systemImage: "text.insert") { model.insertPresented() }
                .appProminentButtonStyle()
            Button(model.isFavorite(smiley) ? "Retirer des favoris" : "Ajouter aux favoris",
                   systemImage: model.isFavorite(smiley) ? "star.slash" : "star") {
                Task { await model.setFavorite(smiley, !model.isFavorite(smiley)) }
            }
            if let search = model.search { keywords(search) }
        }
        .padding()
        .task(id: smiley.code) { await model.search?.loadKeywords(for: smiley.code) }
        .onDisappear { model.search?.resetKeywords() }
    }

    @ViewBuilder
    private func keywords(_ search: SmileySearchModel) -> some View {
        switch search.keywords {
        case .idle:
            EmptyView()
        case .loading:
            ProgressView("Chargement des mots clés…").font(.footnote)
        case .failed(let reason):
            Text(reason).font(.footnote).foregroundStyle(.secondary)
        case .loaded(let words) where words.isEmpty:
            EmptyView()
        case .loaded(let words):
            VStack(alignment: .leading, spacing: 8) {
                Text("Mots clés").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(words, id: \.self) { word in
                            Button(word) { model.searchKeyword(word, requireAll: requireAll) }
                                .buttonStyle(.plain)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(.quaternary, in: Capsule())
                        }
                    }
                }
            }
        }
    }
}
