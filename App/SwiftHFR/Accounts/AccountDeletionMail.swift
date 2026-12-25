import Foundation

// Port of HFRswift/Swift/PlusTab.swift (DeleteAccountMailComposeView, `:139-174`) @ 87fe0d1c. Difference: the recipient (`:150`,
// the same address in legacy) is a build setting, as the alert mail's (ADR 0007, Q-10).
/// The mail asking HFR to delete the user's account. The app only prepares it: the user reads it and sends it from their own
/// mail account, or does not.
struct AccountDeletionMail: Equatable {
    let recipients: [String]
    let subject = "Demande de suppression de compte"
    let body = "Monsieur/Madame,\n\nJe vous écris pour vous demander de supprimer mon compte sur votre forum Hardware.fr. "
        + "Je ne l'utilise plus et je préfère ne plus être membre de ce forum.\n\nSi vous avez besoin de plus d'informations "
        + "pour traiter ma demande, veuillez me contacter à l'adresse email associée à mon compte.\n\nMerci d'avance pour votre "
        + "aide.\n\nCordialement"

    /// The Info.plist key holding HFR's address (`App/Config/Info-Keys.plist`, from `ACCOUNT_DELETION_MAIL_ADDRESS`).
    static let addressKey = "AccountDeletionMailAddress"

    /// The mail for the address in `info`; without a usable one the user fills in the recipient.
    init(info: [String: Any] = Bundle.main.infoDictionary ?? [:]) {
        recipients = (info[Self.addressKey] as? String).flatMap(ModeratorAlertMail.validAddress).map { [$0] } ?? []
    }
}
