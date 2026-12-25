import SwiftUI

/// The two screens that show a state of their own, and what legacy @ 87fe0d1c says there (#1309). The lists show theirs as rows
/// (`ListStateRow`), never through `ScreenStateView`.
enum ScreenStateStyle: Equatable {
    /// A member's profile: `UserProfileView.swift:569-590`.
    case profile
    /// The topic reader: `MessagesView.swift:3358-3370` (loading), `:5199-5207` (failure).
    case reader

    /// The spinner's label: « Chargement du profil... » / « Chargement... ».
    var loadingText: String {
        switch self {
        case .profile: "Chargement du profil..."
        case .reader: "Chargement..."
        }
    }

    /// The stack's spacing under the spinner: legacy's 12 (profile) and 8 (reader).
    var loadingSpacing: CGFloat {
        switch self {
        case .profile: 12
        case .reader: 8
        }
    }

    /// The spinner label's font: the reader's is `.footnote`, the profile's the default.
    var loadingFont: Font {
        switch self {
        case .profile: .body
        case .reader: .footnote
        }
    }

    /// The reader's red line: a load that expired has legacy's own sentence (`MessagesView.swift:3688` @ 87fe0d1c, in « vous », #2030).
    static func readerFailureText(_ error: ListLoadError) -> String {
        ListStateRow.errorText(error == .timedOut ? "Le chargement du topic a expiré. Réessayez." : error.detail)
    }

    /// The profile's failure page: title and symbol (`UserProfileView.swift:576-579`).
    static let profileFailureTitle = "Profil indisponible"
    static let profileFailureSymbol = "person.crop.circle.badge.exclamationmark"
}
