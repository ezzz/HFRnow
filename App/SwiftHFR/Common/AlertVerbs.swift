/// The button titles of the confirmation alerts (#1151, HIG: a button names its action, never « Oui » / « Non »). Constants so a
/// test pins them; the alerts keep their roles (cancel, destructive) as before.
enum AlertVerbs {
    /// Dismisses the question, nothing happens.
    static let cancel = "Annuler"
    /// « Supprimer ce message ? » (destructive).
    static let deleteMessage = "Supprimer"
    /// « Supprimer ce MP ? » (destructive, #676), and the row menu's entry.
    static let deleteConversation = "Supprimer"
    /// « Alerter les modérateurs par email ? ».
    static let prepareModeratorMail = "Préparer l’email"
    /// « Sans stockage MP » (destructive): no MP storage is created.
    static let skipMPStorage = "Ne pas créer"
    /// « Déconnecter le compte courant ? » (destructive, #430).
    static let logOut = "Déconnecter"
    /// « Voir les résultats ? » (destructive, #684): the vote is given up.
    static let showPollResults = "Voir les résultats"
}
