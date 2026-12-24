import HFRModels
import HFRNetwork
import SwiftUI

// Port of HFRswift/Swift/ForumSearchView.swift (ForumSearchView, ForumSearchViewModel) @ 2440d79.
// Differences: GAP-130, 132, 134; the pager follows LOT-046's paths. The result row is `SearchResultRow` (#1716). The magnifier of
// the bar and the search stopped on leaving are legacy's (`:135-151, 160-162` @ 87fe0d1c, #2037).
// #1012 (GAP-978): a large title at landing, then the plain bar title, as the other main screens.
// LOT-185: the pager (legacy `:395-432`) is legacy's glass button row (`PagerToolbar`, #1953); GAP-221.
// #869, #1691: the super favourite of a result is in its menu (`ForumSearchModel.rowFlags`); no swipe on a result, as legacy (#1904).
// #1107: the list look of every list (`listLook`): the Favoris card.

/// "Rechercher sur le forum" (Plus tab): the form, the results of the page on screen and a pager.
struct ForumSearchView: View {
    @Bindable var model: ForumSearchModel
    let forums: ForumListModel
    let reader: ReaderServices
    let composer: ComposerServices?
    @FocusState private var fieldFocused: Bool
    /// "Annuler" ended the load: no result to announce (the loader keeps the previous value).
    @State private var cancelledLoad = false
    @State private var titleVisibility = TitleVisibility()
    /// The result whose page prompt is shown.
    @State private var pagePrompt: TopicSummary?

    var body: some View {
        List {
            // #1107: every row of the list takes its look, once for the whole content.
            Group {
                ScreenLargeTitle(title: "Recherche", visibility: titleVisibility)
                ForumSearchFormSection(model: model, fieldFocused: $fieldFocused, submit: submit)
                resultsSection
            }
            .listLookRows()
        }
        .listLook()
        .screenTitle("Recherche", style: .largeThenInline, visibility: titleVisibility)
        .pagerBar(model.loader.isLoading ? nil : pager, hidden: fieldFocused)
        // Legacy's banner in the pager's place while a search or a page loads (`ForumSearchView.swift:252-259` @ 87fe0d1c, #545).
        .safeAreaInset(edge: .bottom) {
            if model.loader.isLoading {
                ForumSearchStatusBanner(cancel: cancel)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { ForumSearchToolbarButton(model: model, submit: submit, cancel: cancel) }
        }
        // A result opened over the list stops a page load too, as legacy's `.onDisappear` (`ForumSearchView.swift:160-162` @ 87fe0d1c).
        .onDisappear(perform: cancel)
        .navigationDestination(item: $model.selected) { topic in
            if let readerModel = model.reader(for: topic) {
                TopicReaderView(model: readerModel, services: reader, composer: composer).id(model.readerSlot.columnID(for: topic.id))
            } else {
                ReaderUnavailableView(title: "Sujet introuvable")
            }
        }
        .onChange(of: model.loader.isLoading) { wasLoading, isLoading in
            if isLoading { cancelledLoad = false } // One left with the screen has no announcement to skip any more.
            // The results land below the focused field: announce them (a search is a wait with no other cue).
            guard wasLoading, !isLoading else { return }
            guard !cancelledLoad else { cancelledLoad = false; return }
            if let error = model.loader.error {
                AccessibilityNotification.Announcement(error.title).post()
            } else if let content = model.loader.value {
                AccessibilityNotification.Announcement(summary(content)).post()
            }
        }
        .modifier(TopicPagePrompt(topic: $pagePrompt, open: model.open))
        .modifier(RowActionFailureAlert(model: model.rowFlags))
        .onChange(of: forums.loader.value, initial: true) { _, content in model.setCategories(from: content) }
    }

    @ViewBuilder
    private var resultsSection: some View {
        let loader = model.loader
        if let content = loader.value {
            ThemedSection(verbatim: summary(content)) {
                if content.topics.isEmpty {
                    Text(content.notice ?? "Aucun résultat").foregroundStyle(.secondary)
                }
                ForEach(content.topics) { topic in
                    SearchResultRow(topic: topic, isOpened: model.isOpened(topic)) { model.selected = topic }
                        // No swipe: legacy's search results have none (#1904); the super favourite: menu and VoiceOver.
                        .accessibilityActions { flagButtons.voiceOver(topic) }
                        .contextMenu {
                            Group {
                                TopicRowMenu(topic: topic, context: .globalSearch, open: model.open, askPage: { pagePrompt = $0 })
                                flagButtons.menu(topic)
                            }
                            .menuItemsInLabelColor()
                        }
                }
            }
        }
        if loader.isLoading {
            // Under rows already on screen the banner alone says it (`ForumSearchView.swift:216-222` @ 87fe0d1c).
            if loader.value?.topics.isEmpty != false {
                Section {
                    ThemedRows {
                        HStack(spacing: 10) { ProgressView(); Text("Recherche en cours").foregroundStyle(.secondary) }
                            .accessibilityElement(children: .combine)
                    }
                }
            }
        } else if let error = loader.error {
            Section {
                ThemedRows {
                    Label(error.title, systemImage: error.symbol)
                    Text(error.detail).font(.footnote).foregroundStyle(.secondary)
                    Button("Réessayer") { Task { await model.retry() } }
                }
            }
        }
    }

    private var flagButtons: TopicFlagButtons { TopicFlagButtons(model: model.rowFlags) }

    private var pager: PagerToolbar? {
        if let content = model.loader.value, content.previousPath != nil || content.nextPath != nil {
            return PagerToolbar(
                first: .init(enabled: model.canGoToPrevious && content.firstPath != nil) {
                    Task { await model.goToFirstPage() }
                },
                previous: .init(enabled: model.canGoToPrevious) { Task { await model.goToPreviousPage() } },
                next: .init(enabled: model.canGoToNext) { Task { await model.goToNextPage() } },
                last: .init(enabled: model.canGoToNext && content.lastPath != nil) {
                    Task { await model.goToLastPage() }
                },
                // « 1 / 12 », the last page the pager links to, as legacy (`ForumSearchView.swift:390-412` @ 87fe0d1c, #2056).
                status: .pageOf(content.page, content.pageCount)
            )
        }
        return nil
    }

    private func summary(_ content: SearchContent) -> String {
        guard !content.topics.isEmpty else { return "Aucun résultat" }
        return "\(FrenchPlural.count(content.topics.count, "résultat", "résultats")) · p. \(content.page)"
    }

    private func submit() {
        guard model.canSubmit else { return }
        fieldFocused = false
        Task { await model.search() }
    }

    private func cancel() {
        guard model.loader.isLoading else { return }
        cancelledLoad = true
        model.cancel()
    }
}

/// « Recherche en cours » with « Annuler » on a glass banner (`ForumSearchStatusBanner`, `ForumSearchView.swift:362-381` @ 87fe0d1c).
private struct ForumSearchStatusBanner: View {
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Recherche en cours").font(.footnote)
            Spacer(minLength: 8)
            Button("Annuler", action: cancel)
                .font(.footnote.weight(.semibold))
                .controlSize(.small)
                .buttonBorderShape(.capsule)
                .buttonStyle(.glass)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .rect(cornerRadius: 10))
        .glassShadow(opacity: 0.16, radius: 10)
    }
}

/// The bar's button: a magnifier that starts the search, « Annuler » while it runs (`ForumSearchView.swift:135-151` @ 87fe0d1c). Its own
/// view, as the form: it reads the text, so a keystroke must not rebuild the results (#1510).
private struct ForumSearchToolbarButton: View {
    let model: ForumSearchModel
    let submit: () -> Void
    let cancel: () -> Void

    var body: some View {
        if model.loader.isLoading {
            Button("Annuler", action: cancel)
        } else {
            Button("Lancer la recherche", systemImage: "magnifyingglass", action: submit)
                .disabled(!model.canSubmit)
        }
    }
}

/// The form of the search (#1510): its own view, so the text and what derives from it (the submit button's state) are read here
/// and not by `ForumSearchView.body`: a keystroke rebuilds this section, never the results.
private struct ForumSearchFormSection: View {
    @Bindable var model: ForumSearchModel
    var fieldFocused: FocusState<Bool>.Binding
    let submit: () -> Void

    var body: some View {
        Section {
            ThemedRows {
                TextField("Rechercher", text: $model.text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused(fieldFocused)
                    .onSubmit(submit)
                if !model.categories.isEmpty {
                    Picker("Catégorie", selection: $model.category) {
                        ForEach(model.categories) { Text($0.title).tag($0.id) }
                    }
                }
                // Legacy's form (`ForumSearchView.swift:176-200`, `ForumSearchService.swift:11-56` @ 87fe0d1c, #1957): « Type » and
                // « Dans » as segmented pickers, with legacy's labels.
                Picker("Type", selection: $model.matchMode) {
                    Text("Tous les mots").tag(GlobalSearchQuery.MatchMode.allWords)
                    Text("Au moins un mot").tag(GlobalSearchQuery.MatchMode.anyWord)
                    Text("Avancé").tag(GlobalSearchQuery.MatchMode.advanced)
                }
                .pickerStyle(.segmented)
                Picker("Dans", selection: $model.scope) {
                    Text("Titre et contenu").tag(GlobalSearchQuery.Scope.titleAndContent)
                    Text("Titre").tag(GlobalSearchQuery.Scope.title)
                    Text("Contenu").tag(GlobalSearchQuery.Scope.content)
                }
                .pickerStyle(.segmented)
                Picker("Période", selection: $model.period) {
                    ForEach(SearchPeriod.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Button(action: submit) { Label("Rechercher", systemImage: "magnifyingglass") }
                    .disabled(!model.canSubmit)
            }
        }
    }
}
