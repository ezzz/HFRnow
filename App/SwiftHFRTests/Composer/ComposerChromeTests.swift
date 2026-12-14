@testable import SwiftHFR
import Testing

/// The composer's bar: send, close and drafts.
/// On the main actor: `ComposerHeader` is a view, its rules are main-actor isolated.
@MainActor
struct ComposerChromeTests {
    @Test func sendIsGreyedWithNothingToSendProminentWithTextAndASpinnerWhileSending() {
        let empty = ComposerHeader.SendState(isSending: false, canSend: false)
        #expect(!empty.isEnabled)
        #expect(!empty.isProminent)
        #expect(!empty.showsSpinner)
        #expect(empty.label == "Envoyer")
        let ready = ComposerHeader.SendState(isSending: false, canSend: true)
        #expect(ready.isEnabled)
        #expect(ready.isProminent)
        #expect(ready.label == "Envoyer")
        let sending = ComposerHeader.SendState(isSending: true, canSend: false)
        #expect(sending.showsSpinner)
        #expect(!sending.isEnabled)
        #expect(sending.label == "Envoi en cours")
    }

    @Test func closeAndDraftsWaitWhileSending() {
        #expect(ComposerHeader.closeIsEnabled(isSending: false))
        #expect(!ComposerHeader.closeIsEnabled(isSending: true))
        let drafts = ComposerHeader.Drafts(hasDrafts: true, isEnabled: true) {}
        let reading = ComposerHeader.Drafts(hasDrafts: false, isEnabled: false) {}
        let idle = ComposerHeader.draftsAreEnabled(drafts, isSending: false)
        let sending = ComposerHeader.draftsAreEnabled(drafts, isSending: true)
        let unread = ComposerHeader.draftsAreEnabled(reading, isSending: false)
        #expect(idle)
        #expect(!sending)
        #expect(!unread)
    }
}
