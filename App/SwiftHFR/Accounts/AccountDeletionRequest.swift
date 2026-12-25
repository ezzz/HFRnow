import MessageUI
import Observation

// Port of the state of HFRswift/Swift/PlusTab.swift (PlusHomeView, `:12-13, 55-60`; AccountDeletionView, `:80-81, 89-95`)
// @ 87fe0d1c.
/// What « Supprimer mon compte » shows: the prepared mail, or the alert when the device has no mail account.
@MainActor
@Observable
final class AccountDeletionRequest {
    /// The mail sheet is up.
    var isComposing = false
    /// The « Mail indisponible » alert is up.
    var isMailUnavailable = false

    @ObservationIgnored private let canSendMail: @MainActor () -> Bool

    init(canSendMail: @escaping @MainActor () -> Bool = { MFMailComposeViewController.canSendMail() }) {
        self.canSendMail = canSendMail
    }

    /// The user asked to delete the account.
    func prepare() {
        if canSendMail() {
            isComposing = true
        } else {
            isMailUnavailable = true
        }
    }
}
