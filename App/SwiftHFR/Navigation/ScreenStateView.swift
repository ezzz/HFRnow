import SwiftUI

/// What a screen shows while it has no content yet (#693, #1309): a spinner while a load runs (a retry clears the failure, as legacy
/// clears `errorMessage` when a load starts, `UserProfileView.swift:482`, `MessagesView.swift:3682`), else its failure, else nothing.
enum ScreenLoadState: Equatable {
    case failed(ListLoadError)
    case loading
    case idle

    /// `isLoading` is explicit at every call site: a screen that waits for its first content whatever its loader says (the profile,
    /// the reader) passes `loader.isLoading || loader.error == nil`; one omitted by mistake would spin forever.
    init(error: ListLoadError?, isLoading: Bool) {
        if isLoading {
            self = .loading
        } else if let error {
            self = .failed(error)
        } else {
            self = .idle
        }
    }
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
