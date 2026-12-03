import HFRModels
@testable import SwiftHFR
import Testing

/// Issue #1650: on a page without an answer form, logged in (a locked topic, `R122a`), the reply button is drawn greyed with
/// « Sujet fermé » instead of disappearing; logged out it stays hidden (no form there either, `R20`), as with « Pas d'icône ».
struct ReaderReplyButtonTests {
    private func button(
        _ behavior: ReplyButtonBehavior = .forum, loggedIn: Bool = true, form: Bool, target: Bool
    ) -> ReaderReplyButton? {
        ReaderReplyButton.of(behavior: behavior, loggedIn: loggedIn, hasAnswerForm: form, hasReplyTarget: target)
    }

    @Test func loggedInWithoutAFormTheButtonIsAClosedTopic() throws {
        let closed = try #require(button(form: false, target: false))
        #expect(closed == .closed(symbol: "square.and.pencil"))
        #expect(closed.isClosed && closed.title == "Sujet fermé")
        #expect(button(.quick, form: false, target: false) == .closed(symbol: "plus"))
    }

    @Test func withAFormTheButtonReplies() throws {
        let active = try #require(button(form: true, target: true))
        #expect(active == .active(symbol: "square.and.pencil"))
        #expect(!active.isClosed && active.title == "Répondre")
        #expect(button(.quick, form: true, target: true) == .active(symbol: "plus"))
    }

    @Test func loggedOutThereIsNoButton() {
        #expect(button(loggedIn: false, form: false, target: false) == nil)
        #expect(button(.quick, loggedIn: false, form: false, target: false) == nil)
    }

    @Test(arguments: [false, true])
    func theHiddenSettingDrawsNoButton(form: Bool) {
        #expect(button(.hidden, form: form, target: form) == nil)
    }

    /// A form whose link `replyTarget` refuses (another topic or port) is a parser slip, not a locked topic: no button, as before.
    @Test func aRefusedFormLinkIsNotAClosedTopic() {
        #expect(button(form: true, target: false) == nil)
    }
}
