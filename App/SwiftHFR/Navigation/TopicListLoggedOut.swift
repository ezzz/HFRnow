// Port of HFRswift/Swift/Favorites.swift (FavoritesListView, logged-out block `:667-680`, shown when no account is current,
// `:476-478`) and HFRswift/Swift/MainWindow.swift (ForumTopicsListView, filter note `:699-707`) @ 87fe0d1c. Differences: legacy
// draws both as inline rows, left-aligned (`.headline` + `.subheadline`; the note `.footnote`), SwiftHFR as a centred
// `ContentUnavailableView` for the prompt (the shared `EmptyStateView`, #1306) and a left-aligned row for the note; legacy's
// "Ajouter un pseudo" opens its add-account sheet, here the login sheet for a new account. As legacy, the prompt is shown only
// when no account is current (`isLoggedIn` is `currentAccount != nil`, `Favorites.swift:476-478`): a current account whose
// session lapsed is logged in again by « Ajouter un pseudo » in the account menu, with the same pseudo (#1952).

/// The sign-in prompt of Favoris without an account: a title, one line and one button (no refresh: there is nothing to refresh).
struct SignInPrompt: Equatable {
    let title: String
    let message: String
    let systemImage: String
    let action: String
    /// What the button opens: the login of a new account (legacy's add-account sheet).
    let target: LoginTarget
}

extension SignInPrompt {
    /// The prompt for the account state, shared by Favoris, Messages and Bookmarks: with no current account, legacy's
    /// « Ajouter un pseudo »; nil when an account is current, as legacy (`if !isLoggedIn`, `Favorites.swift:667`,
    /// `MPListView.swift:581` @ 87fe0d1c), whatever its session's status. `loading` completes "pour charger …".
    static func make(current: AccountRow?, title: String, systemImage: String, loading: String) -> SignInPrompt? {
        guard current == nil else { return nil }
        return SignInPrompt(
            title: title, message: "Ajoute un pseudo pour charger \(loading).", systemImage: systemImage,
            action: "Ajouter un pseudo", target: .newAccount
        )
    }
}

/// Why Favoris, Suivis and Lus cannot be chosen when logged out: a bold title and a subtitle.
struct FilterNote: Equatable {
    let title: String
    let subtitle: String?
    let systemImage: String
}

extension TopicListModel {
    /// Favoris and Drapeaux without an account (legacy `if !isLoggedIn`, `Favorites.swift:667`); nil on forum lists, which
    /// keep their own wall, once an account is signed in, and while an account is current (`SignInPrompt.make`).
    ///
    /// After a failed load, the same: legacy tests the account before the error, so the prompt shows alone
    /// (`Favorites.swift:666-681`), a first load included; with an account the error row shows (#1309).
    func signInPrompt(current: AccountRow?) -> SignInPrompt? {
        guard source.isFavoritesList else { return nil }
        if loader.error != nil {
            guard current == nil, !isSignedIn else { return nil }
        } else {
            guard case .signInRequired? = loader.value?.emptyReason else { return nil }
        }
        return SignInPrompt.make(
            current: current, title: "Connecte-toi pour accéder aux favoris", systemImage: "star.slash",
            loading: "tes favoris et tes drapeaux"
        )
    }

    /// The note under the filter picker when it cannot be used: legacy's two lines when logged out
    /// (`MainWindow.swift:699-706`), or the app's own note for a list that names no `subcat`.
    var filterNote: FilterNote? {
        guard loader.value != nil, !offersFilter else { return nil }
        guard isSignedIn else {
            return FilterNote(
                title: "Connexion requise pour Favoris, Suivis et Lus",
                subtitle: "Tu peux consulter \"Tous\" sans compte.",
                systemImage: "person.crop.circle.badge.exclamationmark"
            )
        }
        return FilterNote(
            title: "Le filtre n'est pas disponible pour cette liste : choisis « Tous les sous-forums ».",
            subtitle: nil,
            systemImage: "info.circle"
        )
    }
}
