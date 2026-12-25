import SwiftUI

/// A failed load of a screen without content, full-screen: the profile's « Profil indisponible » page
/// (`UserProfileView.swift:576-587` @ 87fe0d1c) or the reader's red « Erreur : … » line with « Réessayer »
/// (`MessagesView.swift:5199-5207`). The lists have neither: their failure is a row (`ListStateRow`, #1309).
struct LoadFailureView: View {
    let error: ListLoadError
    let style: ScreenStateStyle
    let retry: () async -> Void

    var body: some View {
        switch style {
        case .profile:
            ContentUnavailableView {
                Label(ScreenStateStyle.profileFailureTitle, systemImage: ScreenStateStyle.profileFailureSymbol)
            } description: {
                Text(error.detail)
            } actions: {
                button.buttonStyle(.glassProminent)
            }
        case .reader:
            VStack(spacing: 12) {
                Text(ScreenStateStyle.readerFailureText(error))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                button.buttonStyle(.borderedProminent)
            }
            .padding()
        }
    }

    private var button: some View {
        Button("Réessayer") { Task { await retry() } }
    }
}
