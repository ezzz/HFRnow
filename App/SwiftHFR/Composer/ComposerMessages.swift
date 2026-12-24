import Foundation
import HFRClient
import HFRNetwork

/// User-facing texts of the composer (French): legacy's sentences for a failed send, and what to do next for the rest. HFR's own
/// sentence is shown when it gave one. Never the user's text, a token or a cookie.
enum ComposerMessages {
    /// Legacy's sentence for a failed send, whatever was being written (`AnswerView.postMessage`, `AnswerView.swift:1518-1525`;
    /// `ReplyPostingError`, `ReplyService.swift:10-47` @ 87fe0d1c, #2032). A send HFR did not confirm says what legacy says of
    /// the answer it got: HFR's own sentence, the server's error, or « Ooops ».
    static func sendFailure(_ error: PostingError) -> String {
        switch error {
        case .notLoggedIn, .sessionChanged:
            "Session expirée. Merci de vous reconnecter."
        case .rejected(let message), .unconfirmed(.unrecognizedAnswer(let message)), .unconfirmed(.unexpectedConfirmation(let message)):
            message.flatMap { $0.isEmpty ? nil : $0 } ?? "Le serveur a refusé le message."
        case .network(let failure), .unconfirmed(.transport(let failure)):
            sendNetworkFailure(failure)
        case .pollNotOffered:
            "Ce formulaire ne permet plus de créer un sondage sur ce sujet."
        case .invalidPoll:
            "Sondage invalide"
        case .emptyInput, .lineBreak, .tooLong:
            field(error)
        case .unsupportedCharacters(_, let characters):
            unsupported(characters)
        case .unknownSubcategory:
            "Le forum n’offre plus cette sous-catégorie : choisissez-la à nouveau."
        case .invalidFormURL, .formUnavailable, .missingAction, .unsupportedForm, .formMismatch, .subjectNotEditable,
             .optionNotOffered, .deleteNotOffered, .wholeTopicDeletionNotConfirmed:
            "Impossible de charger le formulaire de réponse."
        }
    }

    /// The request failed: legacy reads the status itself, and any `URLError` is « Ooops ».
    private static func sendNetworkFailure(_ error: NetworkError) -> String {
        switch error {
        case .httpStatus(let code, _): "Erreur serveur (\(code))."
        case .invalidResponse: "Réponse serveur invalide."
        case .offline, .timedOut, .cancelled, .invalidRequest, .transport, .unscripted: "Ooops"
        }
    }

    /// Why the edit form could not be opened: nothing was sent, the user can try again.
    static func editUnavailable(_ error: PostingError) -> String {
        switch error {
        case .notLoggedIn, .sessionChanged:
            WriteFailureText.sessionExpired(then: "réessayez")
        case .formUnavailable(let message?):
            message
        case .formUnavailable:
            "Le forum ne propose plus de modifier ce message."
        case .network(let failure):
            network(failure)
        default:
            "Le formulaire de modification du forum n’est pas pris en charge. Actualisez le sujet puis réessayez."
        }
    }

    /// Why a delete did not end with HFR's confirmation. Only `unconfirmed` says it may have gone; it is never sent again alone.
    static func deletion(_ error: PostingError) -> String {
        switch error {
        case .unconfirmed(let uncertainty):
            "Le forum n’a pas confirmé la suppression : le message a peut-être été supprimé. Vérifiez le sujet avant de réessayer."
                + answer(of: uncertainty)
        case .wholeTopicDeletionNotConfirmed:
            "Ce message ouvre le sujet : le supprimer emporterait tout le sujet. Rien n’a été supprimé."
        case .deleteNotOffered:
            "Le forum ne propose pas de supprimer ce message. Rien n’a été supprimé."
        case .notLoggedIn, .sessionChanged:
            WriteFailureText.sessionExpired(then: "réessayez")
        case .rejected(let message?), .formUnavailable(let message?):
            message
        case .network(let failure):
            network(failure)
        default:
            "Le forum n’a pas accepté la suppression : rien n’a été supprimé. Actualisez le sujet puis réessayez."
        }
    }

    /// Why a quote could not be fetched: nothing is added to the reply and nothing was posted.
    static func quote(_ error: QuoteError) -> String {
        switch error {
        case .form(.notLoggedIn):
            return WriteFailureText.sessionExpired(then: "citez à nouveau")
        case .form(.formUnavailable(let message?)):
            return message
        case .form(.network(let failure)):
            return quoteUnreachable(failure)
        case .form, .noQuoteLink, .noQuote:
            return "Le forum n’a pas fourni de citation : rien n’a été ajouté à la réponse."
        case .emptySelection:
            return "Aucun message n’est sélectionné pour la citation."
        case .otherTopic:
            return "Les messages sélectionnés ne sont pas ceux de ce sujet : rien n’a été cité."
        }
    }

    /// Why « Répondre » opened nothing: legacy's sentence for the form it fetches (`prefillComposer`, `MessagesView.swift:4356-4361`;
    /// `ReplyPostingError`, `ReplyService.swift:21-46` @ 87fe0d1c, #2032), the system's own for a request that failed.
    static func reply(_ error: QuoteError) -> String {
        switch error {
        case .form(.network(let failure)): systemSentence(failure) ?? sendNetworkFailure(failure)
        case .form(let error): sendFailure(error)
        case .noQuoteLink, .noQuote, .emptySelection, .otherTopic: quote(error)
        }
    }

    /// The sentence of the `URLError` legacy shows as is; nil when legacy reads the answer itself (a status, no HTTP answer).
    private static func systemSentence(_ error: NetworkError) -> String? {
        let code: URLError.Code? = switch error {
        case .offline: .notConnectedToInternet
        case .timedOut: .timedOut
        case .cancelled: .cancelled
        case .transport(let code): URLError.Code(rawValue: code)
        case .invalidRequest, .unscripted: .badURL
        case .httpStatus, .invalidResponse: nil
        }
        return code.map { URLError($0).localizedDescription }
    }

    private static func quoteUnreachable(_ error: NetworkError) -> String {
        switch error {
        case .offline: "Pas de connexion à internet : la citation n’a pas pu être récupérée."
        case .timedOut: "Le forum ne répond pas : la citation n’a pas pu être récupérée. Réessayez dans quelques instants."
        case .httpStatus(let code, _): "Le forum a renvoyé l’erreur \(code) : la citation n’a pas pu être récupérée."
        case .cancelled, .invalidRequest, .invalidResponse, .transport, .unscripted:
            "La connexion au forum a échoué : la citation n’a pas pu être récupérée. Réessayez."
        }
    }

    /// The new-topic form has a shape the engine refuses.
    private static let unsupportedTopicForm = "Le formulaire de nouveau sujet du forum n’est pas pris en charge : rien n’a été envoyé. "
        + "Réessayez plus tard."

    /// The new-topic form could not be read for its sub-categories; nothing is lost, the topic can still be sent.
    static func subcategoriesUnavailable(_ error: PostingError) -> String {
        switch error {
        case .notLoggedIn:
            WriteFailureText.sessionExpired(then: "envoyez ce sujet")
        case .formUnavailable(let message?):
            message
        case .formUnavailable, .formMismatch, .invalidFormURL, .missingAction, .unsupportedForm:
            unsupportedTopicForm
        default:
            "La liste des sous-catégories n’a pas pu être chargée : le forum appliquera son choix par défaut. Vous pouvez réessayer."
        }
    }

    /// A field the engine refused before anything was sent: empty, on several lines, or longer than the form allows.
    private static func field(_ error: PostingError) -> String {
        switch error {
        case .emptyInput(.text): "Le message est vide."
        case .emptyInput(.subject): "Indiquez un sujet avant d’envoyer."
        case .emptyInput(.recipient): "Indiquez le pseudo du destinataire avant d’envoyer."
        case .lineBreak(let input): "\(name(of: input)) doit tenir sur une ligne."
        case .tooLong(let input, let maximum):
            "\(name(of: input)) dépasse \(maximum) caractères : raccourcissez-le."
        default: "Rien n’a été envoyé."
        }
    }

    private static func name(of input: PostingInput) -> String {
        switch input {
        case .text: "Le message"
        case .subject: "Le sujet"
        case .recipient: "Le destinataire"
        }
    }

    /// What stops a poll from being sent: legacy's sentences (`TopicPollDraft.swift:16-30` @ 87fe0d1c), plus the one-line and
    /// character rules of the other fields.
    static func poll(_ problem: PollProblem) -> String {
        switch problem {
        case .emptyQuestion: "Saisissez la question du sondage."
        case .question(.tooLong): "La question est limitée à 255 caractères."
        case .tooFewAnswers: "Saisissez au moins deux réponses."
        case .tooManyAnswers: "Le sondage est limité à dix réponses."
        case .answer(.tooLong): "Chaque réponse est limitée à 255 caractères."
        case .question(.lineBreak), .answer(.lineBreak): "La question et chaque réponse tiennent sur une ligne."
        case .question(.unsupportedCharacters(let characters)), .answer(.unsupportedCharacters(let characters)):
            "Le forum ne peut pas enregistrer ces caractères : \(characters.map(String.init).joined(separator: " "))."
        case .choicesOutOfRange: "Le nombre de choix dépasse le nombre de réponses."
        case .closingDateNotInFuture: "Choisissez une date de clôture future."
        }
    }

    /// Characters outside the Basic Multilingual Plane: HFR cuts the message at the first one and still answers success
    /// (decision Q-3, `W12`), so they are refused before anything is sent.
    static func unsupported(_ characters: [Character]) -> String {
        let list = characters.map(String.init).joined(separator: " ")
        return "Le forum ne peut pas enregistrer ces caractères : \(list)."
    }

    /// HFR's own sentence when it gave one.
    private static func answer(of uncertainty: PostingUncertainty) -> String {
        switch uncertainty {
        case .unrecognizedAnswer(let message?), .unexpectedConfirmation(let message?):
            " Réponse du forum : « \(message) »"
        case .transport, .unrecognizedAnswer(nil), .unexpectedConfirmation(nil):
            ""
        }
    }

    /// The form could not be fetched, or the POST could not leave: nothing was posted.
    private static func network(_ error: NetworkError) -> String {
        WriteFailureText.network(error, cancelled: "Envoi annulé")
    }
}
