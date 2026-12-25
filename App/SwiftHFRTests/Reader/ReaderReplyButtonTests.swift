import HFRModels
@testable import SwiftHFR
import Testing

/// Issue #1650: on a page of messages served to a member without an answer form (a locked topic, `R122a`), the reply button is
/// drawn greyed with « Sujet fermé » instead of disappearing; logged out it stays hidden (no form there either, `R20`), as with
/// « Pas d'icône », and so does a page HFR served anonymously although the app holds an account (expired session).
struct ReaderReplyButtonTests {
    private func button(
        _ behavior: ReplyButtonBehavior = .forum, loggedIn: Bool = true, served: Bool = true, messages: Bool = true,
        form: Bool, target: Bool
    ) -> ReaderReplyButton? {
        let page = ReaderReplyButton.Page(servedLoggedIn: served, hasMessages: messages, hasAnswerForm: form, hasReplyTarget: target)
        return ReaderReplyButton.of(behavior: behavior, loggedIn: loggedIn, page: page)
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
        #expect(button(loggedIn: false, served: false, form: false, target: false) == nil)
        #expect(button(.quick, loggedIn: false, served: false, form: false, target: false) == nil)
    }

    /// Review of #1654: an account in the app but a page HFR served anonymously (expired session, refused cookies: `R20`/`R31`)
    /// says nothing of the topic: no button, as before.
    @Test func aPageServedAnonymouslyToAnAccountHasNoButton() {
        #expect(button(served: false, form: false, target: false) == nil)
    }

    /// Review of #1654: a page without messages (the maintenance page, a `.hop` notice) has no form either: not a closed topic.
    @Test func aPageWithoutMessagesHasNoButton() {
        #expect(button(messages: false, form: false, target: false) == nil)
    }

    @Test(arguments: [false, true])
    func theHiddenSettingDrawsNoButton(form: Bool) {
        #expect(button(.hidden, form: form, target: form) == nil)
    }

    /// #2030: legacy's `shouldHideReplyComposerButton` (`MessagesView.swift:3274-3279` @ 87fe0d1c): a phone in compact height only.
    @Test func anIPhoneInLandscapeHasNoButton() {
        #expect(ReaderReplyButton.hidesInCompactHeight(isPhone: true, isCompactHeight: true))
        #expect(!ReaderReplyButton.hidesInCompactHeight(isPhone: true, isCompactHeight: false))
        #expect(!ReaderReplyButton.hidesInCompactHeight(isPhone: false, isCompactHeight: true))
        for form in [true, false] {
            let page = ReaderReplyButton.Page(servedLoggedIn: true, hasMessages: true, hasAnswerForm: form, hasReplyTarget: form)
            #expect(ReaderReplyButton.of(behavior: .quick, loggedIn: true, page: page, isHiddenByHeight: true) == nil)
            #expect(ReaderReplyButton.of(behavior: .quick, loggedIn: true, page: page) != nil)
        }
    }

    /// A form whose link `replyTarget` refuses (another topic or port) is a parser slip, not a locked topic: no button, as before.
    @Test func aRefusedFormLinkIsNotAClosedTopic() {
        #expect(button(form: true, target: false) == nil)
    }

    /// #1658, on the captured pages: « Sujet fermé » only on the locked topic a member reads (`R122a`, no `#repondre_form`),
    /// never on the open topic whose form has a rewritten link (`R1658a`), which replies.
    @MainActor @Test(arguments: [
        ("R122a-topic-locked-logged-in.html",
         "https://forum.hardware.fr/hfr/Discussions/Actualite/droits-auteurs-articles-sujet_100217_1.htm",
         ReaderReplyButton.closed(symbol: "square.and.pencil")),
        ("R1658a-topic-no-subcat-last-page-logged-in.html",
         "https://forum.hardware.fr/hfr/apple/unique-forum-released-sujet_1711_513.htm",
         ReaderReplyButton.active(symbol: "square.and.pencil"))
    ])
    func capturedPages(_ file: String, _ pageURL: String, _ expected: ReaderReplyButton) async throws {
        let html = try #require(String(data: try LiveTopicPageSourceTests.capture(file), encoding: .utf8))
        let served = try LiveTopicPageSource.parse(html, pageURL: url(pageURL), normalizer: LiveTopicPageSourceTests.MarkingNormalizer())
        let topic = try #require(served.topicID)
        let reader = TopicReaderModel(target: ReaderTarget(source: .topic(topic)), title: "", source: FakeTopicPages { _ in served })
        await reader.onAppear()
        #expect(served.servedLoggedIn)
        let page = ReaderReplyButton.Page(servedLoggedIn: served.servedLoggedIn, hasMessages: !served.messages.isEmpty,
                                          hasAnswerForm: served.answerURL != nil, hasReplyTarget: reader.replyTarget != nil)
        #expect(ReaderReplyButton.of(behavior: .forum, loggedIn: true, page: page) == expected)
    }
}
