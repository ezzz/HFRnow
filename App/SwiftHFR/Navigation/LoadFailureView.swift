import SwiftUI

/// A failed load: full-screen when nothing is on screen yet, a compact banner when old content stays.
struct LoadFailureView: View {
    let error: ListLoadError
    let retry: () async -> Void
    /// Opens the login of the current account; nil when there is none, and the failure keeps its retry (#1531).
    var relogin: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(error.title, systemImage: error.symbol)
        } description: {
            Text(error.detail)
        } actions: {
            switch error.action(canRelogin: relogin != nil) {
            case .retry:
                Button(FailureAction.retry.title) { Task { await retry() } }
                    .buttonStyle(.borderedProminent)
            case .relogin:
                Button(FailureAction.relogin.title) { relogin?() }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

/// Banner above kept content.
struct LoadFailureBanner: View {
    let error: ListLoadError
    let retry: () async -> Void
    /// Opens the login of the current account; nil when there is none, and the failure keeps its retry (#1531).
    var relogin: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: error.symbol).foregroundStyle(.orange).accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(error.title).scaledFont(.subheadline).bold()
                Text(error.detail).scaledFont(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            switch error.action(canRelogin: relogin != nil) {
            case .retry: Button(FailureAction.retry.title) { Task { await retry() } }
            case .relogin: Button(FailureAction.relogin.title) { relogin?() }
            }
        }
        .padding(12)
        .floatingCard()
        .padding(.horizontal)
    }
}
