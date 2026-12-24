/// The titles of the error and question alerts (#1175, HIG › Alerts: a title says what failed or what is asked,
/// never « Erreur »).
/// Constants so a test pins them; the detail stays in each alert's message.
enum AlertTitles {
    /// A pseudo could not be added to the blocklist or the whitelist.
    static let pseudoAddFailed = "Ajout impossible"
    /// The pseudo typed is already in the list (nothing failed, nothing was added).
    static let pseudoAlreadyListed = "Pseudo déjà dans la liste"
    /// A pseudo could not be removed from the list.
    static let pseudoRemoveFailed = "Suppression impossible"
    /// The unreadable lists could not be set aside (« Repartir de zéro »).
    static let listResetFailed = "Réinitialisation impossible"
    /// The app icon did not change: legacy's alert title (`AppSettingsView.swift:632`).
    static let iconChangeFailed = "Erreur"
    /// The account selected did not become the current one.
    static let accountSwitchFailed = "Changement de compte impossible"
    /// The account could not be removed from the app.
    static let accountRemoveFailed = "Retrait du compte impossible"
    /// The account menu's « Déconnexion » item and the alert it opens (legacy's title, `Favorites.swift:898` @ 87fe0d1c, #430).
    static let logOut = "Déconnexion"
    /// « Marquer comme non lu » was not confirmed by the forum.
    static let markUnreadFailed = "Marquage comme non lu impossible"
    /// A quote could not be fetched (legacy's title, `MessagesView.swift:2990` @ 87fe0d1c, #1722).
    static let quoteFailed = "Citation impossible"
    /// « Répondre » could not fetch the selected quotes (legacy's title, `MessagesView.swift:2992` @ 87fe0d1c, #1722).
    static let replyFailed = "Réponse impossible"
    /// « Supprimer » on a conversation row: legacy's question (`MPListView.swift:713` @ 87fe0d1c, #676).
    static let deleteConversationQuestion = "Supprimer ce MP ?"
    /// « Marquer non lu » or « Supprimer » on a conversation row failed: legacy's title (`MPListView.swift:727` @ 87fe0d1c, #676).
    static let messageActionFailed = "Action impossible"
    /// A favourite flag could not be removed (« Supprimer » on a favourites row).
    static let flagRemoveFailed = "Suppression du drapeau impossible"
    /// A super favourite could not be saved on the device (« Ajouter aux / Retirer des super favoris » on a category row, #869).
    static let superFavoriteSaveFailed = "Enregistrement du super favori impossible"
    /// The first blocklist write of an account that never chose: sync it with MPStorage?
    static let blocklistSyncQuestion = "Synchroniser la liste noire ?"
    /// The first bookmark of an account that never chose: switch MPStorage on?
    static let mpStorageQuestion = "Activer le stockage MP ?"
    /// The storage message cannot be read and the storage went off: legacy's title (`MPStorage.m:889` @ 87fe0d1c, #1717).
    static let mpStorageUnreadable = "Oups !"
    /// « Non » to the MPStorage creation question: confirm going on without it?
    static let mpStorageRefusalQuestion = "Continuer sans stockage MP ?"
    /// The first image upload: send images to the host?
    static let imageHostQuestion = "Envoyer les images à l’hébergeur ?"
    /// « Voir les résultats » of a poll not voted yet: go on, knowing it forfeits the vote (`PollView.swift:167` @ 87fe0d1c, #684)?
    static let pollResultsQuestion = "Voir les résultats ?"
    /// The first GIF search: go through Giphy?
    static let gifServiceQuestion = "Chercher des GIF via Giphy ?"
}
