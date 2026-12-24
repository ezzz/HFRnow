/// The button titles of the confirmation alerts: legacy's own, alert by alert, « Non » / « Oui » where legacy has them (#2033,
/// parity reset: legacy @ 87fe0d1c; #1151's verbs are gone). Constants so a test pins them.
enum AlertVerbs {
    /// Refuses « Supprimer ce message ? », « Alerter les modérateurs par email ? » (`MessagesView.swift:5522, 5535`) and the clipboard's
    /// link (`AnswerView.swift:537`).
    static let non = "Non"
    /// Accepts them (`MessagesView.swift:5523, 5536`; `AnswerView.swift:541`).
    static let oui = "Oui"
    /// Dismisses the other questions, nothing happens.
    static let cancel = "Annuler"
    /// « Supprimer ce MP ? » (destructive, #676), and the row menu's entry.
    static let deleteConversation = "Supprimer"
    /// « Sans stockage MP » (destructive): no MP storage is created.
    static let skipMPStorage = "Ne pas créer"
    /// « Déconnecter le compte courant ? » (destructive, #430).
    static let logOut = "Déconnecter"
    /// « Voir les résultats ? » (destructive, #684): the vote is given up.
    static let showPollResults = "Voir les résultats"
}
