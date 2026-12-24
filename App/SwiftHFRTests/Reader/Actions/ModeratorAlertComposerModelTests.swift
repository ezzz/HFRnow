import Foundation
import HFRClient
import HFRNetwork
@testable import SwiftHFR
import Testing

/// LOT-135: the reason sheet sends once, and HFR's answer decides whether it closes.
@MainActor
struct ModeratorAlertComposerModelTests {
    private final class Ended {
        var sentences: [String] = []
    }

    private func sheet(_ form: ScriptedAlertForm, ended: Ended = Ended(), reason: String = "Spam") -> ModeratorAlertComposerModel {
        let model = ModeratorAlertComposerModel(alert: form.prepared) { ended.sentences.append($0) }
        model.reason = reason
        return model
    }

    @Test func envoyerNeedsAReasonThatIsNotBlank() async {
        let form = ScriptedAlertForm(.success("ok"))
        let model = sheet(form, reason: " \n\t")
        #expect(!model.canSend)
        await model.send()
        #expect(await form.reasons.isEmpty)
        model.reason = "Propos insultants"
        #expect(model.canSend)
    }

    @Test func hfrsConfirmationEndsTheSheetWithItsSentence() async {
        let ended = Ended()
        let form = ScriptedAlertForm(.success(" Un message a été envoyé avec succès aux modérateurs \n"))
        let model = sheet(form, ended: ended, reason: "Spam\nrépété")
        await model.send()
        #expect(ended.sentences == ["Un message a été envoyé avec succès aux modérateurs"])
        #expect(await form.reasons == ["Spam\nrépété"])
        #expect(!model.canSend)
    }

    @Test func aConfirmationWithoutASentenceSaysLegacysText() async {
        let ended = Ended()
        await sheet(ScriptedAlertForm(.success(" \n")), ended: ended).send()
        #expect(ended.sentences == ["Alerte envoyée."])
    }

    /// Any failure is legacy's sentence over the sheet, which stays with the reason (`MessagesView.swift:7493-7516` @ 87fe0d1c, #2033);
    /// only the member's own tap sends again.
    @Test(arguments: [
        (ModeratorAlertError.rejected(message: "Merci de patienter avant de poster à nouveau."),
         "Merci de patienter avant de poster à nouveau."),
        (.rejected(message: nil), "Le serveur a refusé le message."),
        (.emptyReason, "Le message est vide."),
        (.unsupportedCharacters(["😀", "🚀"]), "Le forum ne peut pas enregistrer ces caractères : 😀 🚀."),
        (.notLoggedIn, "Session expirée. Merci de vous reconnecter."),
        (.sessionChanged, "Session expirée. Merci de vous reconnecter."),
        (.unsupportedForm(reason: "select"), "Impossible de charger le formulaire de réponse."),
        (.network(.offline), "Alerte impossible."),
        (.unconfirmed(.unrecognizedAnswer(message: "Réponse inattendue")), "Réponse inattendue"),
        (.unconfirmed(.transport(.timedOut)), "Alerte impossible.")
    ])
    func aFailureKeepsTheSheetAndTheReason(error: ModeratorAlertError, text: String) async {
        let ended = Ended()
        let form = ScriptedAlertForm(.failure(error), .success("ok"))
        let model = sheet(form, ended: ended)
        await model.send()
        #expect(ended.sentences.isEmpty)
        #expect(model.error == text)
        #expect(model.reason == "Spam")
        #expect(await form.reasons.count == 1, "never sent again by the app")
        #expect(model.canSend)
        await model.send()
        #expect(ended.sentences == ["ok"])
    }

    @Test func aSecondTapWhileSendingSendsNothing() async {
        let ended = Ended()
        let form = ScriptedAlertForm(.success("ok"), holds: true)
        let model = sheet(form, ended: ended)
        let first = Task { await model.send() }
        #expect(await eventually { await form.isHolding })
        #expect(model.isSending)
        #expect(!model.canSend)
        let second = Task { await model.send() }
        // The second tap returns at once; if it were sending, it would be held too and `release` frees both.
        _ = await eventually { await form.reasons.count > 1 }
        await form.release()
        await second.value
        await first.value
        #expect(await form.reasons == ["Spam"])
        #expect(ended.sentences == ["ok"])
        #expect(!model.isSending)
    }
}
