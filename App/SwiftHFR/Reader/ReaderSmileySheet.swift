import SwiftUI

// #1682: a tap on a personal smiley of a message, as legacy (the sheet is below; the pointer sits on its type).
/// What a tap on a personal smiley of a message may open: the page's `alt` and `src` are claims, so the code must be a smiley code
/// and the image a personal smiley of the forum's image host (legacy only wired `images/perso/` smileys, `LinkItem.m:100`).
enum ReaderSmileyTap {
    /// The smiley the page named, or nil when either claim is not what HFR serves.
    static func checked(code: String, src: String) -> PickerSmiley? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("[:"), trimmed.hasSuffix("]"), trimmed.count > 3,
              let url = URL(string: src), url.scheme?.lowercased() == "https",
              url.host()?.lowercased() == ImagePolicy.forumImageHost, ImagePolicy.classify(url) == .forum,
              url.port == nil, url.path().hasPrefix("/images/perso/"), !url.pathComponents.contains("..") else { return nil }
        return PickerSmiley(code: trimmed, imageURL: url)
    }
}

/// A smiley the reader shows in its sheet (legacy `SmileySheetState`); a new tap is a new item, so the sheet starts afresh.
struct ReaderSmileyItem: Identifiable {
    let id = UUID()
    let smiley: PickerSmiley
}

// Port of HFRswift/Swift/MessagesView.swift (MessageSmileySheetView :6125-6318, SmileySheetState :3010, the tap :4052) and
// HFRswift/Wrapped/LinkItem.m (the `onClick` of a personal smiley :100-124) @ 87fe0d1c. Differences (GAP-1682, #1682): the sheet is
// built on the picker's model (the account's favourites, the wiki keywords) instead of legacy's `ReplySmileyCacheBridge`; without an
// account it shows the image and the code only (legacy kept the favourites in a device cache); the tap is checked again here, as
// every claim of the page; the image shows a spinner until it is there (`SmileyThumbnailView` reports no failure, so it stays when
// the image cannot be had; the code stays below; legacy says « Image indisponible »).
/// The sheet of a tapped smiley: its image, its code, the favourite toggle and the wiki keywords (legacy `MessageSmileySheetView`).
struct ReaderSmileySheet: View {
    let smiley: PickerSmiley
    /// The account's favourites and wiki lookups; nil without an account (image and code only). Built once per sheet: a re-render of
    /// the reader must not hand the sheet a new model and drop its state.
    @State private var picker: SmileyPickerModel?
    @Environment(\.dismiss) private var dismiss
    /// Legacy's key: the image's size, remembered.
    @AppStorage("MessageSmileySheetCompactImage") private var isCompact = false
    @State private var hasImage = false

    /// The sheet of `smiley`; `composer` is the current account's services, nil when logged out.
    init(smiley: PickerSmiley, composer: ComposerServices?) {
        self.smiley = smiley
        _picker = State(initialValue: composer.map { services in
            let panel = services.smileyPanel()
            return panel.picker(catalogue: [], search: panel.search)
        })
    }

    var body: some View {
        ThemedNavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    preview
                    Text(smiley.code).font(.title3.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity)
                    if let picker { favoriteButton(picker) }
                    if let search = picker?.search { keywords(search) }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle("Smiley")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(isCompact ? "Grand" : "Petit", systemImage: isCompact ? "plus.magnifyingglass" : "minus.magnifyingglass") {
                        isCompact.toggle()
                    }
                }
                SheetCloseToolbarItem { dismiss() }
            }
            .overlay(alignment: .top) {
                if let notice = picker?.notice { ToastCapsule(text: notice) { picker?.clearNotice() }.padding(.top, 8) }
            }
        }
        .presentationDetents([.medium])
        // The result of the favourite is read out (the toast is never cleared under VoiceOver), as the picker does.
        .task(id: picker?.noticeSerial) {
            guard let notice = picker?.notice else { return }
            AccessibilityNotification.Announcement(notice).post()
        }
        .task { await picker?.loadFavorites() }
        .task { await picker?.search?.loadKeywords(for: smiley.code) }
        .onDisappear { picker?.search?.resetKeywords() }
    }

    private var preview: some View {
        SmileyThumbnailView(url: smiley.imageURL, contentMode: .scaleAspectFit, hasImage: $hasImage)
            .padding(6)
            .scaleEffect(isCompact ? 0.7 : 0.95)
            .animation(.easeInOut(duration: 0.16), value: isCompact)
            .overlay { if !hasImage { ProgressView() } }
            .padding(.horizontal, 34)
            .frame(maxWidth: .infinity, minHeight: 124, maxHeight: 124)
            .background(Color.secondary.opacity(0.12), in: .rect(cornerRadius: 14))
            .accessibilityHidden(true)
    }

    private func favoriteButton(_ picker: SmileyPickerModel) -> some View {
        let isFavorite = picker.isFavorite(smiley)
        return Button(isFavorite ? "Retirer des favoris" : "Ajouter aux favoris", systemImage: isFavorite ? "star.slash" : "star") {
            Task { await picker.setFavorite(smiley, !isFavorite) }
        }
        .controlSize(.large)
        .frame(maxWidth: .infinity)
        .modifier(FavoriteStyle(isFavorite: isFavorite))
    }

    @ViewBuilder
    private func keywords(_ search: SmileySearchModel) -> some View {
        switch search.keywords {
        case .idle, .loaded([]):
            EmptyView()
        case .loading:
            ProgressView("Chargement des mots clés…").font(.footnote).frame(maxWidth: .infinity)
        case .failed(let reason):
            Text(reason).font(.footnote).foregroundStyle(.secondary)
        case .loaded(let words):
            Text(words.joined(separator: "  ")).font(.footnote.monospaced()).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The favourite button: prominent glass to add, glass to remove (legacy `favoriteButton`, `MessagesView.swift:6177-6191` @ 87fe0d1c).
private struct FavoriteStyle: ViewModifier {
    let isFavorite: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if isFavorite { content.buttonStyle(.glass) } else { content.buttonStyle(.glassProminent) }
    }
}

/// Presents the sheet of the smiley the reader was asked to show.
struct ReaderSmileySheetModifier: ViewModifier {
    @Binding var item: ReaderSmileyItem?
    let composer: ComposerServices?

    func body(content: Content) -> some View {
        content.sheet(item: $item) { item in
            ReaderSmileySheet(smiley: item.smiley, composer: composer)
        }
    }
}

extension View {
    /// The sheet of a tapped smiley (#1682).
    func readerSmileySheet(_ item: Binding<ReaderSmileyItem?>, composer: ComposerServices?) -> some View {
        modifier(ReaderSmileySheetModifier(item: item, composer: composer))
    }
}
