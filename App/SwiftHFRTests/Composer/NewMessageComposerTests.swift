import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage
@testable import SwiftHFR
import Testing

/// The new-MP link of a profile or of a message's "MP" action (`R45b` meta, HFR-PROTOCOL §6 profile links).
let newMessageLink = url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=prive&sond=&p=1&subcat=&dest=user1&subcatgroup=0")

/// The target of `newMessageLink`.
let newMessageTarget: NewMessageTarget = {
    guard let target = NewMessageTarget(link: newMessageLink) else { preconditionFailure("The R45b link is a new-MP link") }
    return target
}()

/// HFR's confirmation of a new private message (`W10`, HFR-PROTOCOL §7 E15): it refreshes to the list, no thread named.
let newMessageConfirmed = PostingResult(
    action: .newPrivateMessage, message: "Votre message a été posté avec succès !",
    refreshURL: url("https://forum.hardware.fr/forum1.php?config=hfr.inc&cat=prive&page=1&subcat=0&sondage=0&owntopic=0")
)

/// The new private message composer (LOT-128): its read-only recipient, subject and text, what it sends, and no draft (#2034).
@MainActor
struct NewMessageComposerTests {
    private let target = newMessageTarget

    private func composer(
        _ poster: ScriptedPoster, drafts: DraftStore = DraftStore(persistence: InMemoryDraftPersistence())
    ) -> ReplyComposerModel {
        ReplyComposerModel(
            composing: .newPrivateMessage(target), services: ComposerFixture.services(poster: poster, drafts: drafts),
            autosaveDelay: .seconds(60)
        )
    }

    // MARK: Target

    /// The message's author, as legacy (`MessagesView.swift:4313` @ 87fe0d1c), whatever the link's `dest` became on the way: a `+` read
    /// as a space or not, a raw `&` or `#` that cuts it. What the composer shows is what is sent.
    @Test(arguments: [
        ("Jean + Luc", "Jean+%2B+Luc"), ("Jean + Luc", "Jean%20+%20Luc"), ("Zoé & Cie", "Zo%E9%20&%20Cie"), (" Noël\n", "autre")
    ])
    func theRecipientIsTheMessagesAuthor(author: String, dest: String) async throws {
        let link = url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=prive&dest=\(dest)&subcatgroup=0")
        let context = MessageMenuContext(numreponse: 42, author: author, actions: MessageActions(privateMessageURL: link))
        let target = try #require(PrivateMessageActionHandler.target(of: context))
        let pseudo = author.trimmingCharacters(in: .whitespacesAndNewlines)
        let poster = ScriptedPoster([.success(newMessageConfirmed)])
        let model = ReplyComposerModel(composing: .newPrivateMessage(target), services: ComposerFixture.services(poster: poster))
        model.successWait = { _ in }
        await model.start()
        #expect(model.recipient == pseudo)
        #expect(model.title == "MP à \(pseudo)")
        model.update(subject: "Sujet")
        model.update(text: "Bonjour")
        await model.send()
        #expect(poster.calls.map(\.recipient) == [pseudo])
        #expect(poster.calls.first?.formURL == link)
    }

    /// Without an author the link's `dest` stands in.
    @Test func withoutAnAuthorTheLinkNamesTheRecipient() {
        #expect(NewMessageTarget(link: newMessageLink, author: " \n")?.recipient == "user1")
    }

    @Test func theLinkNamesTheRecipient() {
        #expect(target.recipient == "user1")
        #expect(target.formURL == newMessageLink)
        #expect(ComposerTarget.newPrivateMessage(target).draftContext == nil)
    }

    @Test(arguments: [
        "http://forum.hardware.fr/message.php?config=hfr.inc&cat=prive&dest=user1",
        "https://forum.hardware.fr:8443/message.php?config=hfr.inc&cat=prive&dest=user1",
        "https://example.invalid/message.php?config=hfr.inc&cat=prive&dest=user1",
        "https://forum.hardware.fr/message.php?config=hfr.inc&cat=13&dest=user1"
    ])
    func aLinkOffTheForumOrNotPrivateIsNoTarget(_ link: String) {
        #expect(NewMessageTarget(link: url(link)) == nil)
    }

    // MARK: Sending

    @Test func aConfirmedMessageSendsTheThreeFieldsOnce() async {
        let poster = ScriptedPoster([.success(newMessageConfirmed)])
        let model = composer(poster)
        await model.start()
        #expect(model.recipient == "user1")
        model.update(subject: " Rendez-vous ")
        model.update(text: "Bonjour\nà demain")
        await model.send()
        #expect(poster.calls == [
            .init(text: "Bonjour\nà demain", formURL: newMessageLink, recipient: "user1", subject: "Rendez-vous")
        ])
        #expect(model.toast?.text == "Hooray")
        #expect(model.closeReason == .sent(newMessageConfirmed))
    }

    @Test func sendNeedsASubjectAndAText() async {
        let model = composer(ScriptedPoster([]))
        await model.start()
        model.update(text: "Bonjour")
        #expect(!model.canSend)
        model.update(subject: "Sujet")
        #expect(model.canSend)
        model.update(text: " ")
        #expect(!model.canSend)
    }

    /// A link that names nobody has no one to write to, and the recipient cannot be typed.
    @Test func aLinkThatNamesNobodyCannotBeSent() async throws {
        let nobody = try #require(NewMessageTarget(link: url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=prive&dest=")))
        let model = ReplyComposerModel(
            composing: .newPrivateMessage(nobody), services: ComposerFixture.services(poster: ScriptedPoster([]))
        )
        await model.start()
        model.update(subject: "Sujet")
        model.update(text: "Bonjour")
        #expect(model.recipient.isEmpty)
        #expect(!model.canSend)
    }

    @Test func aCharacterHFRWouldCutIsRefusedInTheSubject() async {
        let poster = ScriptedPoster([.success(newMessageConfirmed)])
        let model = composer(poster)
        await model.start()
        model.update(subject: "Fête 🎉")
        model.update(text: "Bonjour")
        await model.send()
        #expect(poster.calls.isEmpty)
        #expect(model.toast?.text.contains("🎉") == true)
    }

    @Test func aRefusalNamesTheField() {
        #expect(ComposerMessages.sendFailure(.tooLong(.subject, maximum: 70)).contains("Le sujet dépasse 70"))
        #expect(ComposerMessages.sendFailure(.lineBreak(.recipient)).contains("Le destinataire"))
        #expect(ComposerMessages.sendFailure(.emptyInput(.recipient)).contains("destinataire"))
    }

    // MARK: Draft

    /// Legacy keeps no draft of a new MP (`composerPersistsDraft = false`, `MessagesView.swift:4320` @ 87fe0d1c): nothing is written while
    /// typing, on a failed send, in the background or on close, and an earlier version's stored draft is ignored, not deleted.
    @Test func aNewMessageKeepsNoDraftAndIgnoresAStoredOne() async throws {
        let persistence = CountingDraftPersistence()
        let drafts = DraftStore(persistence: persistence)
        let context = DraftContext.privateMessage(recipient: "user1")
        try await drafts.save("Texte d’avant", subject: "Sujet d’avant", for: context, account: ComposerFixture.account)
        let model = composer(ScriptedPoster([.failure(.network(.offline))]), drafts: drafts)
        await model.start()
        #expect(model.subject.isEmpty && model.text.isEmpty)
        persistence.failSaves(true) // a write would show the drafts' warning
        model.update(subject: "Sujet")
        model.update(text: "Bonjour")
        #expect(!model.keepsDraft)
        await model.send()
        #expect(model.text == "Bonjour", "a failed send keeps the text on screen")
        await model.flushDraft()
        await model.requestClose()
        #expect(model.closeReason == .discardedDraft)
        #expect(model.draftWarning == nil)
        #expect(await drafts.draft(for: context, account: ComposerFixture.account)?.text == "Texte d’avant")
    }

    @Test func aReplyHasNoSubjectNorRecipient() async {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        let model = ComposerFixture.model(poster: ScriptedPoster([]), drafts: drafts)
        await model.start()
        model.update(subject: "Sujet")
        #expect(!model.isNewMessage)
        #expect(model.subject.isEmpty)
        #expect(model.recipient.isEmpty)
        #expect(!model.keepsDraft)
    }

    // MARK: Live poster

    @Test func theLivePosterRefusesALinkOffTheForumWithoutARequest() async {
        // `.invalid` never resolves: even without the engine's check, nothing could reach a server.
        let poster = LiveReplyPoster(session: HFRSession())
        await #expect(throws: PostingError.invalidFormURL) {
            try await poster.newPrivateMessage(
                to: "user1", subject: "Sujet", text: "texte", formURL: url("https://example.invalid/message.php?cat=prive")
            )
        }
    }
}
