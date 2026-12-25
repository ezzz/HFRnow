import MessageUI
import SwiftUI

// Port of HFRswift/Swift/PlusTab.swift (DeleteAccountMailComposeView, `:139-181`) @ 87fe0d1c. UIKit: SwiftUI has no mail composer.
/// The system mail composer, filled with `mail`; it closes when the user sends, saves or cancels.
struct AccountDeletionMailComposer: UIViewControllerRepresentable {
    let mail: AccountDeletionMail
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator {
        Coordinator(onDismiss: { dismiss() })
    }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let composer = MFMailComposeViewController()
        composer.mailComposeDelegate = context.coordinator
        composer.setSubject(mail.subject)
        composer.setToRecipients(mail.recipients)
        composer.setMessageBody(mail.body, isHTML: false)
        return composer
    }

    func updateUIViewController(_ uiViewController: MFMailComposeViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        private let onDismiss: () -> Void

        init(onDismiss: @escaping () -> Void) {
            self.onDismiss = onDismiss
        }

        // UIKit calls it on the main thread; the protocol does not say so in every SDK.
        nonisolated func mailComposeController(
            _ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: (any Error)?
        ) {
            MainActor.assumeIsolated { onDismiss() }
        }
    }
}

extension View {
    /// Shows what `request` asks for: the prepared mail, or legacy's « Mail indisponible » alert with `unavailableMessage`.
    func accountDeletionMail(_ request: AccountDeletionRequest, unavailableMessage: String) -> some View {
        modifier(AccountDeletionMailPresenter(request: request, unavailableMessage: unavailableMessage))
    }
}

private struct AccountDeletionMailPresenter: ViewModifier {
    @Bindable var request: AccountDeletionRequest
    let unavailableMessage: String

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $request.isComposing) {
                AccountDeletionMailComposer(mail: AccountDeletionMail())
            }
            .alert("Mail indisponible", isPresented: $request.isMailUnavailable) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(unavailableMessage)
            }
    }
}
