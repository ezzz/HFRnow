/// The titles of the error and question alerts: legacy's where legacy has the alert (#2033, legacy @ 87fe0d1c), what failed or what
/// is asked elsewhere (#1175).
/// Constants so a test pins them; the detail stays in each alert's message.
enum AlertTitles {
    /// A pseudo of the blocklist or the whitelist could not be added or removed, the lists could not be reset, or the app icon did
    /// not change: legacy's alert title (`AppSettingsView.swift:632, 735`).
    static let error = "Erreur"
    /// The account selected did not become the current one.
    static let accountSwitchFailed = "Changement de compte impossible"
    /// The account could not be removed from the app.
    static let accountRemoveFailed = "Retrait du compte impossible"
    /// The account menu's « Déconnexion » item and the alert it opens (legacy's title, `Favorites.swift:898` @ 87fe0d1c, #430).
    static let logOut = "Déconnexion"
    /// A quote could not be fetched (legacy's title, `MessagesView.swift:2990` @ 87fe0d1c, #1722).
    static let quoteFailed = "Citation impossible"
    /// « Répondre » could not fetch the selected quotes (legacy's title, `MessagesView.swift:2992` @ 87fe0d1c, #1722).
    static let replyFailed = "Réponse impossible"
    /// « Supprimer » on a conversation row: legacy's question (`MPListView.swift:713` @ 87fe0d1c, #676).
    static let deleteConversationQuestion = "Supprimer ce MP ?"
    /// An action on a row of a list failed: a flag, a super favourite, « Marquer non lu », « Supprimer ». Legacy's title in every list
    /// (`MPListView.swift:726`, `Favorites.swift:907`, `MainWindow.swift:940` @ 87fe0d1c).
    static let actionFailed = "Action impossible"
    /// The question that creates the storage message: legacy's title (`MPStorage.m:91` @ 87fe0d1c, #2035).
    static let mpStorageCreation = "Stockage MP"
    /// The storage went off, its message unreadable or not created: legacy's title (`MPStorage.m:763, 889` @ 87fe0d1c, #1717, #2035).
    static let mpStorageOff = "Oups !"
    /// The storage could not be switched on: legacy's title (`AppSettingsView.swift:629` @ 87fe0d1c, #2035).
    static let mpStorageSwitchFailed = "Erreur"
    /// « Voir les résultats » of a poll not voted yet: go on, knowing it forfeits the vote (`PollView.swift:167` @ 87fe0d1c, #684)?
    static let pollResultsQuestion = "Voir les résultats ?"
}
