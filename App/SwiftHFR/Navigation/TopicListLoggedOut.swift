// Port of HFRswift/Swift/Favorites.swift (FavoritesListView, logged-out block `:667-680`, shown when no account is current,
// `:476-478`) and HFRswift/Swift/MainWindow.swift (ForumTopicsListView, filter note `:699-707`) @ 87fe0d1c. Differences: legacy
// draws both as inline rows, left-aligned (`.headline` + `.subheadline`; the note `.footnote`), SwiftHFR as a centred
// `ContentUnavailableView` for the prompt (the shared `EmptyStateView`, #1306) and a left-aligned row for the note; legacy's
// "Ajouter un pseudo" opens its add-account sheet, here the login sheet for a new account; a current account (any status)
// gets "Se reconnecter", as the account button, a state legacy's prompt does not have (#824, GAP-037).

/// The sign-in prompt of Favoris without an account: a title, one line and one button (no refresh: there is nothing to refresh).
struct SignInPrompt: Equatable {
    let title: String
    let message: String
    let systemImage: String
    let action: String
    /// What the button opens: a new account, or the current one.
    let target: LoginTarget
}

extension SignInPrompt {
    /// The prompt for the account state, shared by Favoris and Messages: no account adds one, any current account signs in
    /// again (whatever its status: a current account the page was not fetched with needs its session back, not a second
    /// pseudo). `loading` completes "pour charger …".
    static func make(current: AccountRow?, title: String, systemImage: String, loading: String) -> SignInPrompt {
        guard let current else {
            return SignInPrompt(
                title: title, message: "Ajoute un pseudo pour charger \(loading).", systemImage: systemImage,
                action: "Ajouter un pseudo", target: .newAccount
            )
        }
        let message = current.status == .expired
            ? "Ta session a expiré : reconnecte-toi pour charger \(loading)."
            : "Reconnecte-toi pour charger \(loading)."
        return SignInPrompt(
            title: title, message: message, systemImage: systemImage, action: "Se reconnecter",
            target: .existing(id: current.id, displayName: current.displayName)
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
    /// Favoris and Drapeaux without a usable account (legacy `if !isLoggedIn`, `Favorites.swift:667`); nil on forum lists, which
    /// keep their own wall, and once an account is signed in. Like the account button: no account at all adds one, any
    /// current account signs in again (`AccountMenuButton.swift:53-56`).
    ///
    /// Without an account it shows at once, alone, whatever the load does: legacy tests the account before any load state
    /// (`Favorites.swift:476-478`, `:666-681`, #1309). With an account it waits for the page, and a failed load shows the error row.
    ///
    /// - Parameter accountsAreRead: false until the stored accounts are read: no `current` account then says nothing yet, so a
    ///   signed-in member never sees the prompt flash at launch.
    func signInPrompt(current: AccountRow?, accountsAreRead: Bool = true) -> SignInPrompt? {
        guard source.isFavoritesList else { return nil }
        if current == nil, accountsAreRead {
            // Never over rows: a page read without an account has none.
            guard !isSignedIn, !showsRows || loader.value?.isEmpty == true else { return nil }
        } else {
            guard loader.error == nil, case .signInRequired? = loader.value?.emptyReason else { return nil }
        }
        return SignInPrompt.make(
            current: current, title: "Connecte-toi pour accéder aux favoris", systemImage: "star.slash",
            loading: "tes favoris et tes drapeaux"
        )
    }

    /// The prompt for the app's accounts; without an account model (tests, previews) only the page says a login is needed.
    func signInPrompt(accounts: AccountsModel?) -> SignInPrompt? {
        signInPrompt(current: accounts?.current, accountsAreRead: accounts?.hasRestored ?? false)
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
