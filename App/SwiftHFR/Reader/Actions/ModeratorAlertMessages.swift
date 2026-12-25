import HFRClient
import HFRNetwork

/// What « Alerte impossible » says (LOT-135): legacy's sentences, for the form as for the send (`ReplyPostingError`,
/// `ReplyService.swift:21-46`; `submitAlert` and `openModerationAlertComposer`, `MessagesView.swift:4603-4607, 7512-7516` @ 87fe0d1c,
/// #2033). HFR's own sentence is shown when it refused. Never the reason, a token or a cookie.
enum ModeratorAlertMessages {
    static func failure(_ error: ModeratorAlertError) -> String {
        switch error {
        case .notLoggedIn, .sessionChanged:
            "Session expirée. Merci de vous reconnecter."
        case .invalidLink, .formUnavailable, .unsupportedForm:
            "Impossible de charger le formulaire de réponse."
        case .emptyReason:
            "Le message est vide."
        case .unsupportedCharacters(let characters):
            ComposerMessages.unsupported(characters)
        case .rejected(let message), .unconfirmed(.unrecognizedAnswer(let message)), .unconfirmed(.unexpectedConfirmation(let message)):
            message.flatMap { $0.isEmpty ? nil : $0 } ?? "Le serveur a refusé le message."
        case .network(let failure), .unconfirmed(.transport(let failure)):
            network(failure)
        }
    }

    /// Legacy reads the status itself and has one sentence for any other `URLError`.
    private static func network(_ error: NetworkError) -> String {
        switch error {
        case .httpStatus(let code, _): "Erreur serveur (\(code))."
        case .invalidResponse: "Réponse serveur invalide."
        case .offline, .timedOut, .cancelled, .invalidRequest, .transport, .unscripted: "Alerte impossible."
        }
    }
}
