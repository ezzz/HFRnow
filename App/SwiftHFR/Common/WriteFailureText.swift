import HFRNetwork

/// The sentences shown when a write (reply, edit, vote, alert, login, flag) failed on the network or on an expired session
/// (#1538), defined once so a wording change reaches every write. The catalogs keep their own cases (HFR's refusals, form
/// errors) and call these two. Never the user's text, a token or a cookie.
enum WriteFailureText {
    /// What the user is told for a failed exchange: what happened, whether anything left, and what to do.
    /// - Parameters:
    ///   - cancelled: the sentence for a cancellation, which names the write (« Envoi annulé », « Vote annulé »).
    ///   - consequence: what became of the write, after the cause; nil for a read-style sentence (login), which says
    ///     only what failed and what to do (and offers « Vérifiez le réseau » offline).
    static func network(_ error: NetworkError, cancelled: String, consequence: String? = "rien n’a été envoyé") -> String {
        let outcome = consequence.map { " : \($0)" } ?? ""
        switch error {
        case .offline:
            return "Pas de connexion à internet" + outcome
                + (consequence == nil ? ". Vérifiez le réseau puis réessayez." : ". Réessayez une fois connecté.")
        case .timedOut:
            return "Le forum ne répond pas" + outcome + ". Réessayez dans quelques instants."
        case .cancelled:
            return cancelled + outcome + "."
        case .httpStatus(let code, _):
            return "Le forum a renvoyé l’erreur \(code)" + outcome + ". Réessayez plus tard."
        case .invalidRequest, .invalidResponse, .transport, .unscripted:
            return "La connexion au forum a échoué" + outcome + ". Réessayez."
        }
    }

    /// The session is gone and nothing was sent: where to sign in again, then what the user does next
    /// (`action` is a verb phrase such as « votez », « alertez à nouveau », « renvoyez la réponse »).
    static func sessionExpired(then action: String) -> String {
        "Votre session a expiré : rien n’a été envoyé. Ajoutez de nouveau votre compte depuis le menu des comptes, puis \(action)."
    }
}
