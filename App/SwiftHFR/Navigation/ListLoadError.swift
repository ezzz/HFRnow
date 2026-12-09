import HFRModels
import HFRNetwork

/// Why a list could not be loaded, in terms the screen can act on (retry, wait, sign in).
enum ListLoadError: Error, Equatable, Sendable {
    /// No connection.
    case offline
    /// The server did not answer in time.
    case timedOut
    /// The server answered with an error status.
    case server(status: Int)
    /// HFR is in maintenance; carries HFR's message.
    case maintenance(String)
    /// The page asks for a login the session does not have; carries HFR's message.
    case notAuthenticated(String)
    /// The page does not look like the expected list; retrying may help, the page may also have changed.
    case unreadable
    /// The offline reader was asked for a page that was never saved (LOT-139).
    case notSaved
    /// A saved page exists but cannot be read (damaged, or written by another format version); it has to be deleted (LOT-139).
    case savedPageUnreadable
    /// A third-party service that is not the forum did not answer in time; carries its name (the Alertes Qualitay feed, #1553).
    case serviceTimedOut(service: String)
    /// The load was superseded or cancelled: not shown to the user.
    case cancelled
    /// Any other transport failure.
    case other

    /// Maps a transport failure.
    init(_ error: NetworkError) {
        switch error {
        case .offline: self = .offline
        case .timedOut: self = .timedOut
        case .cancelled: self = .cancelled
        case .httpStatus(let code, _): self = .server(status: code)
        case .invalidRequest, .invalidResponse, .transport, .unscripted: self = .other
        }
    }

    /// Maps a parser failure.
    init(_ failure: ListPageFailure) {
        switch failure {
        case .maintenance(let message): self = .maintenance(message)
        case .notAuthenticated(let message): self = .notAuthenticated(message)
        case .malformed: self = .unreadable
        }
    }

    /// Short title of the failure.
    var title: String {
        switch self {
        case .offline: "Pas de connexion"
        case .timedOut: "Le forum ne répond pas"
        case .serviceTimedOut: "Le service ne répond pas"
        case .server: "Erreur du forum"
        case .maintenance: "Forum en maintenance"
        case .notAuthenticated: "Connexion requise"
        case .unreadable: "Page illisible"
        case .notSaved: "Page non enregistrée"
        case .savedPageUnreadable: "Page enregistrée illisible"
        case .cancelled, .other: "Chargement impossible"
        }
    }

    /// One-line explanation; never contains a URL, a cookie or a token.
    var detail: String {
        switch self {
        case .offline: "Vérifie ta connexion puis réessaie."
        case .timedOut: "Réessaie dans un instant."
        case .serviceTimedOut(let service): "\(service) n'a pas répondu à temps. Réessaie dans un moment."
        case .server(let status): "Le serveur a répondu avec le code \(status)."
        case .maintenance(let message), .notAuthenticated(let message): message
        case .unreadable: "HFR a renvoyé une page inattendue."
        case .notSaved: "Cette page n’a pas été enregistrée pour la lecture hors ligne."
        case .savedPageUnreadable: "Supprime ce sujet dans la liste hors ligne (Réglages), puis enregistre-le de nouveau."
        case .cancelled, .other: "Réessaie."
        }
    }

    /// SF Symbol matching the failure.
    var symbol: String {
        switch self {
        case .offline: "wifi.slash"
        case .timedOut, .serviceTimedOut: "clock.badge.exclamationmark"
        case .maintenance: "wrench.and.screwdriver"
        case .notAuthenticated: "lock"
        case .server, .unreadable, .notSaved, .savedPageUnreadable, .cancelled, .other: "exclamationmark.triangle"
        }
    }
}

/// The one action a failure screen offers.
enum FailureAction: Equatable, Sendable {
    /// Load again.
    case retry
    /// Log in again with the current account (`LoginView(target: .existing)`).
    case relogin

    /// The button's label.
    var title: String {
        switch self {
        case .retry: "Réessayer"
        case .relogin: "Se reconnecter"
        }
    }
}

extension ListLoadError {
    /// What the screen offers for this failure (#1531). The account lacks `md_id`, known before any request
    /// (`profileReloginRequired`): retrying cannot succeed, so the action is the login, whatever HFR answers to a profile
    /// request (403 today, 404 or an empty 200 later, #1532). Without an account to log in again, the retry stays.
    func action(canRelogin: Bool) -> FailureAction {
        canRelogin && self == .profileReloginRequired ? .relogin : .retry
    }
}
