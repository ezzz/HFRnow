import HFRClient
import HFRNetwork

/// User-facing texts of the poll sheet (French). Each says whether the vote was counted and what to do next; HFR's own
/// sentence is shown when it gave one. Never a token or a cookie.
enum PollMessages {
    /// Shown when HFR confirmed the vote: HFR's sentence, else ours.
    static func confirmed(_ result: PollVoteResult) -> String {
        result.message.isEmpty ? "Votre vote a bien été pris en compte." : result.message
    }

    /// What to tell the user about a vote that did not end with HFR's confirmation. The sheet
    /// reloads the topic when the vote may have been counted (`PollModel`).
    static func message(for error: PollVoteError) -> String {
        switch error {
        case .notVotable:
            "Ce sondage n’accepte plus de vote."
        case .unsupportedPoll:
            "Ce type de sondage n’est pas encore pris en charge : votez depuis le site. Rien n’a été envoyé."
        case .invalidChoice, .missingToken:
            "Choisissez une réponse ou actualisez le sujet, puis réessayez. Rien n’a été envoyé."
        case .sessionNotConfirmed(let health):
            session(health)
        case .loginChanged:
            session(.unconfirmed(.sessionChanged))
        case .notLoggedIn:
            "Le forum vous considère comme déconnecté : le vote n’a pas été compté. "
                + "Ajoutez de nouveau votre compte depuis le menu des comptes, puis votez."
        case .alreadyVoted:
            "Vous avez déjà voté à ce sondage (ou un de vos pseudos liés)."
        case .rejected(let message):
            message ?? "Le forum a refusé le vote : rien n’a été compté. Actualisez le sujet puis réessayez."
        case .unconfirmed:
            "Le forum n’a pas confirmé le vote : il a peut-être été compté. "
                + "Actualisez le sujet pour voir le sondage ; ne votez pas à nouveau avant de l’avoir vu."
        case .network(let error):
            network(error)
        }
    }

    /// How many answers a multi-choice poll takes, legacy's words (`PollView.swift:232` @ 87fe0d1c); nil for a single choice.
    static func choicesHint(maxChoices: Int) -> String? {
        maxChoices > 1 ? "\(maxChoices) choix possibles" : nil
    }

    /// What « Voir les résultats » costs, legacy's words (`PollView.swift:173` @ 87fe0d1c).
    static let showResultsWarning = "Le forum indique qu'après cette action, vous ne pourrez plus voter à ce sondage."
    /// The request was confirmed but the reloaded page shows no results, legacy's words (`PollView.swift:79` @ 87fe0d1c).
    static let resultsNotLoaded = "Action envoyée, mais les résultats n'ont pas pu être chargés."

    /// What to tell the user about « Voir les résultats » when it did not end with HFR's confirmation: `message(for:)`, without
    /// the sentences that speak of a vote sent.
    static func resultsMessage(for error: PollVoteError) -> String {
        switch error {
        case .unsupportedPoll:
            "Ce type de sondage n’est pas encore pris en charge : regardez les résultats depuis le site. Rien n’a été envoyé."
        case .invalidChoice, .missingToken:
            "Actualisez le sujet, puis réessayez. Rien n’a été envoyé."
        case .sessionNotConfirmed(.expired):
            WriteFailureText.sessionExpired(then: "réessayez")
        case .sessionNotConfirmed(.unconfirmed(.sessionChanged)), .loginChanged:
            "Le compte connecté a changé : rien n’a été envoyé. Réessayez."
        case .notLoggedIn:
            "Le forum vous considère comme déconnecté : la demande n’a pas été prise en compte. "
                + "Ajoutez de nouveau votre compte depuis le menu des comptes, puis réessayez."
        case .rejected(let message):
            message ?? "Le forum a refusé la demande. Actualisez le sujet puis réessayez."
        case .unconfirmed:
            "Le forum n’a pas confirmé la demande : elle a peut-être été prise en compte. Actualisez le sujet pour voir le sondage."
        case .network(let error):
            WriteFailureText.network(error, cancelled: "Demande annulée")
        case .notVotable, .alreadyVoted, .sessionNotConfirmed:
            message(for: error)
        }
    }

    /// The session check before the vote did not say `valid`: expired, another login adopted, or HFR proved nothing.
    private static func session(_ health: SessionHealth) -> String {
        switch health {
        case .expired:
            WriteFailureText.sessionExpired(then: "votez")
        case .unconfirmed(.sessionChanged):
            "Le compte connecté a changé : rien n’a été envoyé. Votez à nouveau."
        case .valid, .unconfirmed:
            "Impossible de vérifier votre session : rien n’a été envoyé. Réessayez dans quelques instants."
        }
    }

    private static func network(_ error: NetworkError) -> String {
        WriteFailureText.network(error, cancelled: "Vote annulé")
    }
}
