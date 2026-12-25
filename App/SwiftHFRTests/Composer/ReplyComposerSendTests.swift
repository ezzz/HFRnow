import Foundation
import HFRClient
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// Sending a reply: success only on HFR's confirmation, legacy's toast (#2032), the text and its draft kept on every other
/// outcome, non-BMP characters refused before anything is sent, one send at a time.
@MainActor
struct ReplyComposerSendTests {
    @Test func aConfirmedReplyIsSentOnceThroughTheTopicFormAndClearsTheDraft() async {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let poster = ScriptedPoster([.success(replyConfirmed)])
        let composer = ComposerFixture.model(poster: poster, drafts: drafts)
        await composer.start()
        composer.update(text: "Bonjour\nà tous")
        await composer.send()
        #expect(poster.calls == [ScriptedPoster.Call(text: "Bonjour\nà tous", formURL: replyFormURL)])
        #expect(composer.closeReason == .sent(replyConfirmed))
        #expect(composer.toast == ResultToastState(text: "Hooray", isSuccess: true))
        #expect(await ComposerFixture.storedText(drafts) == nil)
    }

    /// « Hooray » shows for legacy's 0.8 s before the composer closes (`AnswerView.swift:1493-1517` @ 87fe0d1c): still sending, so
    /// nothing can be typed, closed or sent a second time under it, and the draft is already gone.
    @Test func hoorayShowsBeforeTheComposerCloses() async {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let poster = ScriptedPoster([.success(replyConfirmed)])
        let composer = ComposerFixture.model(poster: poster, drafts: drafts)
        var waited: [Duration] = []
        composer.successWait = { delay in
            waited.append(delay)
            #expect(composer.toast?.text == "Hooray")
            #expect(composer.closeReason == nil)
            #expect(composer.isSending)
            await composer.requestClose()
            await composer.send()
            #expect(composer.closeReason == nil)
            #expect(await ComposerFixture.storedText(drafts) == nil)
        }
        await composer.start()
        composer.update(text: "Bonjour")
        await composer.send()
        #expect(waited == [.milliseconds(800)])
        #expect(composer.closeReason == .sent(replyConfirmed))
        #expect(poster.calls.count == 1)
    }

    /// Legacy's sentence for each failure (`ReplyService.swift:21-46`, `AnswerView.swift:1518-1525` @ 87fe0d1c).
    @Test(arguments: [
        (PostingError.notLoggedIn, "Session expirée. Merci de vous reconnecter."),
        (.sessionChanged, "Session expirée. Merci de vous reconnecter."),
        (.formUnavailable(message: "Ce sujet est fermé"), "Impossible de charger le formulaire de réponse."),
        (.unsupportedForm(reason: "x"), "Impossible de charger le formulaire de réponse."),
        (.network(.httpStatus(code: 503, url: replyFormURL)), "Erreur serveur (503)."),
        (.unconfirmed(.transport(.httpStatus(code: 500, url: replyFormURL))), "Erreur serveur (500)."),
        (.network(.invalidResponse), "Réponse serveur invalide."),
        (.network(.offline), "Ooops"),
        (.unconfirmed(.transport(.timedOut)), "Ooops"),
        (.rejected(message: "Flood"), "Flood"),
        (.rejected(message: nil), "Le serveur a refusé le message."),
        (.unconfirmed(.unrecognizedAnswer(message: "Texte inattendu")), "Texte inattendu"),
        (.unconfirmed(.unrecognizedAnswer(message: nil)), "Le serveur a refusé le message."),
        (.emptyInput(.text), "Le message est vide.")
    ])
    func aFailureIsLegacysSentence(_ failure: PostingError, _ sentence: String) {
        #expect(ComposerMessages.sendFailure(failure) == sentence)
    }

    @Test(arguments: [
        PostingError.rejected(message: "Vous devez remplir tous les champs avant de poster ce message"),
        .rejected(message: nil),
        .notLoggedIn,
        .formUnavailable(message: "Ce sujet est fermé"),
        .formUnavailable(message: nil),
        .sessionChanged,
        .network(.offline),
        .network(.timedOut),
        .network(.httpStatus(code: 503, url: replyFormURL)),
        .invalidFormURL,
        .formMismatch(expected: .reply, actual: .edit),
        .unconfirmed(.transport(.timedOut)),
        .unconfirmed(.unrecognizedAnswer(message: nil)),
        .unconfirmed(.unexpectedConfirmation(message: "Votre message a été édité avec succès !"))
    ])
    func everyOtherOutcomeKeepsTheTextAndTheDraftAndSaysWhatHappened(_ failure: PostingError) async {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let poster = ScriptedPoster([.failure(failure)])
        let composer = ComposerFixture.model(poster: poster, drafts: drafts)
        await composer.start()
        composer.update(text: "Ma réponse")
        await composer.send()
        #expect(composer.closeReason == nil)
        #expect(composer.text == "Ma réponse")
        #expect(composer.toast == ResultToastState(text: ComposerMessages.sendFailure(failure), isSuccess: false))
        #expect(composer.canSend)
        #expect(await ComposerFixture.storedText(drafts) == "Ma réponse")
        #expect(poster.calls.count == 1, "never sent again by the app")
    }

    @Test func charactersOutsideTheBMPAreRefusedBeforeAnythingIsSent() async {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let poster = ScriptedPoster([.success(replyConfirmed)])
        let composer = ComposerFixture.model(poster: poster, drafts: drafts)
        await composer.start()
        composer.update(text: "avant 😀 après 😀 ❤ é 🇫🇷")
        await composer.send()
        #expect(poster.calls.isEmpty)
        #expect(composer.closeReason == nil)
        #expect(composer.toast?.text == ComposerMessages.unsupported(["😀", "🇫🇷"]))
        #expect(composer.text == "avant 😀 après 😀 ❤ é 🇫🇷")
    }

    @Test func bmpCharactersAreSent() async {
        let poster = ScriptedPoster([.success(replyConfirmed)])
        let composer = ComposerFixture.model(poster: poster)
        await composer.start()
        composer.update(text: "☺ ❤ é ü ß")
        await composer.send()
        #expect(poster.calls.map(\.text) == ["☺ ❤ é ü ß"])
    }

    @Test func blankTextCannotBeSent() async {
        let poster = ScriptedPoster([.success(replyConfirmed)])
        let composer = ComposerFixture.model(poster: poster)
        await composer.start()
        composer.update(text: " \n\t ")
        #expect(!composer.canSend)
        await composer.send()
        #expect(poster.calls.isEmpty)
    }

    @Test func aSecondSendWhileOneRunsSendsNothingAndTypingIsIgnored() async {
        let gate = ReaderGate()
        let poster = ScriptedPoster([.success(replyConfirmed), .success(replyConfirmed)], gate: gate)
        let composer = ComposerFixture.model(poster: poster)
        await composer.start()
        composer.update(text: "Une fois")
        let first = Task { await composer.send() }
        await gate.untilArrived()
        #expect(composer.isSending)
        #expect(!composer.canSend)
        await composer.send()
        composer.update(text: "Une fois, modifié")
        await composer.requestClose()
        await gate.open()
        await first.value
        #expect(poster.calls.count == 1)
        #expect(composer.closeReason == .sent(replyConfirmed))
    }

    @Test func theDraftHoldsTheExactTextBeforeTheRequestLeaves() async {
        let gate = ReaderGate()
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let poster = ScriptedPoster([.success(replyConfirmed)], gate: gate)
        let composer = ComposerFixture.model(poster: poster, drafts: drafts)
        await composer.start()
        composer.update(text: "Texte envoyé")
        let send = Task { await composer.send() }
        await gate.untilArrived()
        #expect(await ComposerFixture.storedText(drafts) == "Texte envoyé")
        await gate.open()
        await send.value
        #expect(await ComposerFixture.storedText(drafts) == nil)
    }

    @Test func aPendingAutosaveNeverBringsTheDraftBackAfterAConfirmedSend() async throws {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let poster = ScriptedPoster([.success(replyConfirmed)])
        let composer = ComposerFixture.model(poster: poster, drafts: drafts, autosaveDelay: .milliseconds(20))
        await composer.start()
        composer.update(text: "Envoyé vite")
        await composer.send()
        await composer.waitForAutosave() // a write that outlived the send lands here, before the check
        #expect(await ComposerFixture.storedText(drafts) == nil)
    }

    /// The toast goes by itself after legacy's 1.6 s; the text stays.
    @Test func theToastGoesByItself() async {
        let sleeper = ManualSleeper()
        let composer = ComposerFixture.model(poster: ScriptedPoster([.failure(.network(.offline))]))
        composer.toastTimer.sleep = sleeper.sleep
        composer.toastTimer.isVoiceOverRunning = { false }
        await composer.start()
        composer.update(text: "Un")
        await composer.send()
        #expect(composer.toast?.text == "Ooops")
        await sleeper.waitUntilAsked(1)
        #expect(sleeper.asked == [.milliseconds(1_600)])
        await sleeper.finish(0)
        #expect(composer.toast == nil)
        #expect(composer.text == "Un")
    }
}
