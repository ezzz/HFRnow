import SwiftUI

/// What a screen shows while it has no content yet (#693): its failure first (a retry keeps it until a load succeeds, as
/// `ContentLoader` keeps the error), else a spinner while a load runs, else nothing.
enum ScreenLoadState: Equatable {
    case failed(ListLoadError)
    case loading
    case idle

    /// `isLoading` is explicit at every call site: a screen that waits for its first content whatever its loader says (the profile,
    /// the reader) passes true; one omitted by mistake would spin forever.
    init(error: ListLoadError?, isLoading: Bool) {
        if let error {
            self = .failed(error)
        } else {
            self = isLoading ? .loading : .idle
        }
    }
}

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

    /// The profile's failure page: title and symbol (`UserProfileView.swift:576-579`).
    static let profileFailureTitle = "Profil indisponible"
    static let profileFailureSymbol = "person.crop.circle.badge.exclamationmark"
}

/// The loading / failure view of a screen without content, built on `LoadFailureView` (#693, #1309).
struct ScreenStateView: View {
    let state: ScreenLoadState
    let style: ScreenStateStyle
    let retry: () async -> Void
    /// Opens the login of the current account for the failure that asks for one (#1531); nil keeps the retry.
    var relogin: (() -> Void)?

    var body: some View {
        switch state {
        case .failed(let error):
            LoadFailureView(error: error, style: style, retry: retry, relogin: relogin)
        case .loading:
            // Centred in all the space it is given (an overlay, or the profile's body).
            VStack(spacing: style.loadingSpacing) {
                ProgressView()
                Text(style.loadingText)
                    .font(style.loadingFont)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .idle:
            EmptyView()
        }
    }
}

/// The one empty state of a screen (#693): what is missing, why, and a refresh; or, when refreshing cannot help, one other action
/// (Favoris without an account: "Ajouter un pseudo", #824).
struct EmptyStateView: View {
    let title: String
    let symbol: String
    var message: String?
    var action: (title: String, run: () -> Void)?
    let refresh: () async -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            if let message { Text(message) }
        } actions: {
            if let action {
                Button(action.title, action: action.run).buttonStyle(.borderedProminent)
            } else {
                Button("Actualiser") { Task { await refresh() } }
            }
        }
    }
}
