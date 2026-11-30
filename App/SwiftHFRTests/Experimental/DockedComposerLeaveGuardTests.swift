import HFRStorage
@testable import SwiftHFR
import Testing

/// #1568: the reader's docked composer in the split (the iPhone Duo's inner screen) keeps the sheet's safety. While it holds text
/// or sends, a tap in the list or sidebar column asks the composer's own close question, or does nothing during a send; an
/// empty composer shields nothing.
@MainActor
struct DockedComposerLeaveGuardTests {
    @Test func anEmptyComposerShieldsNothing() async {
        let leaveGuard = DockedComposerLeaveGuard()
        let composer = ComposerFixture.model(poster: ScriptedPoster([]))
        await composer.start()
        leaveGuard.opened(composer)
        #expect(!leaveGuard.isShielding)
        await leaveGuard.tapOutside()
        #expect(!composer.isAskingClose && composer.closeReason == nil, "nothing asked, nothing closed")
    }

    @Test func withTextATapOutsideAsksTheComposersCloseQuestion() async {
        let leaveGuard = DockedComposerLeaveGuard()
        let composer = ComposerFixture.model(poster: ScriptedPoster([]))
        await composer.start()
        composer.update(text: "Un brouillon")
        leaveGuard.opened(composer)
        #expect(leaveGuard.isShielding)
        await leaveGuard.tapOutside()
        #expect(composer.isAskingClose, "the ✕'s « Garder ce texte ? »")
        #expect(composer.closeReason == nil, "nothing closed before the user chooses")
        // Closed by its own question: the columns work again.
        await composer.keepDraftAndClose()
        #expect(!leaveGuard.isShielding)
    }

    @Test func duringASendATapOutsideDoesNothingAndTheSendLands() async {
        let gate = ReaderGate()
        let leaveGuard = DockedComposerLeaveGuard()
        let composer = ComposerFixture.model(poster: ScriptedPoster([.success(replyConfirmed)], gate: gate))
        await composer.start()
        composer.update(text: "Envoyé")
        leaveGuard.opened(composer)
        let send = Task { await composer.send() }
        await gate.untilArrived()
        #expect(composer.isSending && leaveGuard.isShielding)
        await leaveGuard.tapOutside()
        #expect(!composer.isAskingClose && composer.closeReason == nil)
        await gate.open()
        await send.value
        #expect(composer.closeReason == .sent(replyConfirmed))
        #expect(!leaveGuard.isShielding)
    }

    @Test func onlyTheComposerItHoldsIsReleased() async {
        let leaveGuard = DockedComposerLeaveGuard()
        let shown = ComposerFixture.model(poster: ScriptedPoster([]))
        let other = ComposerFixture.model(poster: ScriptedPoster([]))
        await shown.start()
        shown.update(text: "Texte")
        leaveGuard.opened(shown)
        leaveGuard.closed(other.id)
        #expect(leaveGuard.isShielding, "another presenter's close leaves this one")
        leaveGuard.closed(shown.id)
        #expect(!leaveGuard.isShielding && leaveGuard.composer == nil)
    }
}
