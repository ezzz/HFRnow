import Foundation
@testable import SwiftHFR
import Testing

/// « Supprimer mon compte » (#1726): legacy's mail (`PlusTab.swift:55-107, 139-174` @ 87fe0d1c). No test shows the composer or
/// sends anything, and none carries the forum's address (Q-10).
@MainActor
struct AccountDeletionTests {
    @Test func theMailOpensWhenTheDeviceCanSendMail() {
        let request = AccountDeletionRequest(canSendMail: { true })
        #expect(!request.isComposing)
        request.prepare()
        #expect(request.isComposing)
        #expect(!request.isMailUnavailable)
    }

    @Test func withoutAMailAccountTheAlertShowsInstead() {
        let request = AccountDeletionRequest(canSendMail: { false })
        request.prepare()
        #expect(!request.isComposing)
        #expect(request.isMailUnavailable)
    }

    @Test func theMailIsLegacysWordForWord() {
        let mail = AccountDeletionMail(info: [AccountDeletionMail.addressKey: "contact@example.org"])
        #expect(mail.recipients == ["contact@example.org"])
        #expect(mail.subject == "Demande de suppression de compte")
        #expect(mail.body == """
        Monsieur/Madame,

        Je vous écris pour vous demander de supprimer mon compte sur votre forum Hardware.fr. Je ne l'utilise plus et je préfère \
        ne plus être membre de ce forum.

        Si vous avez besoin de plus d'informations pour traiter ma demande, veuillez me contacter à l'adresse email associée à \
        mon compte.

        Merci d'avance pour votre aide.

        Cordialement
        """)
    }

    @Test func theCommittedBuildSettingReachesTheMail() {
        #expect(AccountDeletionMail().recipients.count == 1)
    }

    @Test(arguments: ["", "$(ACCOUNT_DELETION_MAIL_ADDRESS)", "a@b.c,d@e.f"])
    func anUnusableAddressIsLeftOut(address: String) {
        #expect(AccountDeletionMail(info: [AccountDeletionMail.addressKey: address]).recipients.isEmpty)
    }
}
