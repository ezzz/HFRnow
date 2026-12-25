import Foundation
import HFRModels
import HFRParsing
import HFRStorage
import Observation

/// The sections of the picker, in display order.
enum PickerSectionKind: String, CaseIterable, Sendable {
    /// The editor palette of the catalogue.
    case basic
    /// The favourites of the HFR account (`#dynamic_smilies`).
    case forum
    /// The favourites of the app (LOT-064).
    case appFavorites

    /// The header, in French.
    var title: String {
        switch self {
        case .basic: "Smileys basiques"
        case .forum: "Smileys du forum"
        case .appFavorites: "Favoris de l’app"
        }
    }
}

/// What a section shows besides its smileys.
enum PickerSectionState: Equatable, Sendable {
    /// The smileys are listed (never empty).
    case smileys
    /// Still being read (forum favourites).
    case loading
    /// The section is empty; the text says why and what to do.
    case empty(String)
    /// The section could not be read; the text tells why.
    case failed(String)
}

/// One section of the picker: its smileys, or the reason there are none.
struct PickerSection: Identifiable, Equatable, Sendable {
    let kind: PickerSectionKind
    let smileys: [PickerSmiley]
    let state: PickerSectionState
    var id: PickerSectionKind { kind }
    var title: String { kind.title }
}

/// One cell of the picker: the code to insert and the image to show.
struct PickerSmiley: Identifiable, Hashable, Sendable {
    let code: String
    let imageURL: URL
    var id: String { code }
}

// Port of HFRswift/Swift/AnswerView.swift (CombinedSmileyPickerView state, updateFavoriteSmiley) @ 2440d79. Differences: search in
// SmileySearchModel (LOT-105, GAP-088), favourites from LOT-064's store, the forum section is read from the composer's form (#600,
// GAP-087). The three sections, their words and the favourite button off for a forum favourite are legacy's (`:2119`, `:2342-2375` @
// 87fe0d1c, #2055).
/// State of the smiley picker (LOT-104): the editor's catalogue, the account's app favourites, and what the user chose.
///
/// Port of `CombinedSmileyPickerView` (`HFRswift/Swift/AnswerView.swift:1051-1470` @ 2440d79); the search is
/// `SmileySearchModel`. The basic palette inserts on tap; a forum or app favourite, or a search result, opens its
/// detail, which inserts it, or adds it to or removes it from the app favourites. Favourites are LOT-064's store
/// (legacy `SmileyCache` semantics); the forum favourites are the `#dynamic_smilies` of the composer's own form.
@MainActor
@Observable
final class SmileyPickerModel: Identifiable {
    /// Unique per sheet.
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }

    /// The legacy "Smileys basiques": catalogue entries flagged for the editor, in catalogue order.
    private(set) var basic: [PickerSmiley]
    /// The account's app favourites, oldest first.
    private(set) var favorites: [PickerSmiley] = []
    /// The favourites of the HFR account, read from the composer's form; `nil` until read, `[]` when it lists none.
    private(set) var forum: [PickerSmiley]?
    /// Whether reading the forum favourites failed (the section then says so and nothing is invented).
    private(set) var forumFailed = false
    /// The smiley whose detail is open.
    var presented: PickerSmiley?
    /// A short French message after a favourite change or a store failure; nil when nothing to say.
    var notice: String? { toast?.text }
    /// It as legacy's toast (`presentToast`, `AnswerView.swift:1643-1651` @ 87fe0d1c, #2051): ⚠ for « Erreur :/ »
    /// and the app's own failures.
    private(set) var toast: ResultToastState?
    /// Clears the notice by itself, and never under VoiceOver (#1541).
    let noticeTimer = ConfirmationAutoDismiss()
    /// Grows with every notice, so the same text twice is announced twice (the timer no longer clears it under VoiceOver).
    private(set) var noticeSerial = 0
    /// The favourites store cannot be read: its section says so and offers « Repartir de zéro » (#1182).
    private(set) var favoritesAreUnreadable = false
    /// The smiley the user chose to insert; the sheet reads it once and closes.
    private(set) var chosen: PickerSmiley?

    /// The forum search, history and wiki keywords (LOT-105); nil when there is no account to search with.
    let search: SmileySearchModel?

    /// The haptic of a favourite change (#1705); a test records it through `HapticFeedback`'s `perform`.
    @ObservationIgnored var haptics = HapticFeedback.live

    private let store: AppSmileyFavoritesStore
    private let account: String
    private let forumLoader: (@Sendable () async -> [ForumSmiley]?)?

    /// A picker over `catalogue` for `account`; call `loadFavorites()` when the sheet opens.
    /// `forumLoader` reads the account's forum favourites (nil result: could not be read); nil without a form to read them from.
    init(
        catalogue: [CommonSmiley], store: AppSmileyFavoritesStore, account: String, search: SmileySearchModel? = nil,
        forumLoader: (@Sendable () async -> [ForumSmiley]?)? = nil
    ) {
        self.search = search
        self.forumLoader = forumLoader
        basic = catalogue.filter(\.isEditorSmiley).map { PickerSmiley(code: $0.code, imageURL: $0.url) }
        self.store = store
        self.account = account
    }

    /// Reads the bundled catalogue; empty if the resource cannot be decoded (the panel then says it is unavailable).
    static func bundledCatalogue() -> [CommonSmiley] { bundled }

    private static let bundled: [CommonSmiley] = (try? CommonSmileyCatalog.bundled()) ?? []

    /// Reads the favourites of the account from the store.
    func loadFavorites() async {
        favorites = await store.favorites(for: account).map { PickerSmiley(code: $0.code, imageURL: $0.url) }
        favoritesAreUnreadable = await store.loadFailure() != nil
        if favoritesAreUnreadable {
            say("Les favoris sont illisibles pour le moment : ils ne seront pas enregistrés.", isSuccess: false)
        }
    }

    /// « Repartir de zéro », after the member confirmed (#1182): the unreadable favourites file is set aside as `.corrupt`
    /// (never deleted) and the favourites start empty and writable.
    func discardUnreadableFavorites() async {
        do throws(SmallStoreError) {
            try await store.discardUnreadableData()
        } catch {
            say(UnreadableDataRecovery.failure, isSuccess: false)
            return
        }
        clearNotice()
        await loadFavorites()
    }

    /// The sections in display order, each with its smileys or its empty, loading or failed message.
    var sections: [PickerSection] {
        [
            basic.isEmpty
                ? PickerSection(kind: .basic, smileys: [], state: .failed("Catalogue de smileys indisponible."))
                : PickerSection(kind: .basic, smileys: basic, state: .smileys),
            forumSection,
            favoritesSection
        ]
    }

    /// The app favourites section while it is empty (legacy `:2369`).
    static let noFavoritesText = "Aucun favori dans l’app pour le moment."
    /// The forum section while it is empty (legacy `:2359`).
    static let noForumSmileysText = "Aucun smiley forum disponible."

    private var favoritesSection: PickerSection {
        if favoritesAreUnreadable {
            return PickerSection(kind: .appFavorites, smileys: [], state: .failed(Self.unreadableFavoritesText))
        }
        return favorites.isEmpty
            ? PickerSection(kind: .appFavorites, smileys: [], state: .empty(Self.noFavoritesText))
            : PickerSection(kind: .appFavorites, smileys: favorites, state: .smileys)
    }

    /// The favourites section while the store cannot be read (#1182).
    static let unreadableFavoritesText = "Les favoris de l’app sont illisibles : ils ne sont pas modifiés."

    private var forumSection: PickerSection {
        if let forum, !forum.isEmpty { return PickerSection(kind: .forum, smileys: forum, state: .smileys) }
        if forum != nil {
            return PickerSection(kind: .forum, smileys: [], state: .empty(Self.noForumSmileysText))
        }
        if forumFailed {
            return PickerSection(kind: .forum, smileys: [], state: .failed("Smileys du forum indisponibles pour le moment."))
        }
        let state: PickerSectionState = forumLoader == nil ? .empty(Self.noForumSmileysText) : .loading
        return PickerSection(kind: .forum, smileys: [], state: state)
    }

    /// Reads the forum favourites from the composer's form; a failure is shown, never replaced by an empty list.
    func loadForum() async {
        guard let forumLoader, forum == nil else { return }
        if let loaded = await forumLoader() {
            forum = loaded.map { PickerSmiley(code: $0.code, imageURL: $0.url) }
            forumFailed = false
        } else {
            forumFailed = true
        }
    }

    /// Reads the forum favourites again after a failure (the failed section's "Réessayer"); shows the loading state meanwhile.
    func retryForum() async {
        guard forumFailed else { return }
        forumFailed = false
        await loadForum()
    }

    /// A tap on a forum favourite opens its detail, like an app favourite.
    func tap(forum smiley: PickerSmiley) {
        presented = smiley
    }

    /// Whether `smiley` is one of the account's favourites (exact code, as legacy).
    func isFavorite(_ smiley: PickerSmiley) -> Bool {
        favorites.contains { $0.code == smiley.code }
    }

    /// Whether the detail may add or remove `smiley`: not for a forum favourite, as legacy (`allowsFavoriteToggle`, `:2119`).
    func allowsFavoriteToggle(_ smiley: PickerSmiley) -> Bool {
        forum?.contains(smiley) != true
    }

    /// A tap on a basic smiley inserts it (legacy `tapBehavior: .insertDirectly`).
    func tap(basic smiley: PickerSmiley) {
        chosen = smiley
    }

    /// A tap on a favourite opens its detail (legacy `tapBehavior: .showDetails`).
    func tap(favorite smiley: PickerSmiley) {
        presented = smiley
    }

    /// A tap on a search result opens its detail, like a favourite (legacy shows the same card for both).
    func tap(result smiley: PickerSmiley) {
        presented = smiley
    }

    /// A keyword of the detail was tapped: the detail closes and the keyword is searched (legacy `search(using:)`).
    func searchKeyword(_ keyword: String, requireAll: Bool) {
        presented = nil
        search?.submit(keyword, requireAll: requireAll)
    }

    /// The detail's "Insérer": the smiley goes to the composer.
    func insertPresented() {
        chosen = presented
        // The detail goes away with the choice, so the panel never closes over it (#1177).
        presented = nil
    }

    /// Adds or removes `smiley` from the favourites, with legacy's messages (`AnswerView.swift:737-760`).
    func setFavorite(_ smiley: PickerSmiley, _ add: Bool) async {
        do throws(SmallStoreError) {
            if add {
                try await store.add(code: smiley.code, url: smiley.imageURL, account: account)
            } else {
                try await store.remove(code: smiley.code, account: account)
            }
        } catch {
            say("Erreur :/", isSuccess: false)
            return
        }
        favorites = await store.favorites(for: account).map { PickerSmiley(code: $0.code, imageURL: $0.url) }
        // Legacy `AnswerView.swift:1553` @ 87fe0d1c: a light impact on success only, before the notice.
        haptics.impact(.light)
        say(add ? "Smiley ajouté aux favoris" : "Smiley retiré des favoris", isSuccess: true)
        // A removed favourite has no detail to show any more.
        if !add, presented?.code == smiley.code { presented = nil }
    }

    /// Shows `text` and arms the timer that clears it.
    private func say(_ text: String, isSuccess: Bool) {
        toast = ResultToastState(text: text, isSuccess: isSuccess)
        noticeSerial += 1
        noticeTimer.arm(delay: ResultToastState.delay) { [weak self] in self?.clearNotice() }
    }

    /// Clears the notice once shown.
    func clearNotice() {
        noticeTimer.cancel()
        toast = nil
    }
}
