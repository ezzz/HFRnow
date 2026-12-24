import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// The composer's header title per target, legacy's wording @ 87fe0d1c (#1721).
@MainActor
struct ComposerTitleTests {
    private func title(_ target: ComposerTarget) -> String {
        ReplyComposerModel(composing: target, services: ComposerFixture.services(poster: ScriptedPoster([]))).title
    }

    private func newMessage(to recipient: String) throws -> ComposerTarget {
        .newPrivateMessage(try #require(NewMessageTarget(
            link: url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=prive&sond=0&p=1&subcat=0&dest=\(recipient)&subcatgroup=0")
        )))
    }

    /// `MessagesView.swift:3043-3050`: a reply and a quote are « Répondre ».
    @Test func aReplyIsRepondre() {
        #expect(title(.reply(replyTarget)) == "Répondre")
    }

    /// `MessagesView.swift:3048`: « Édition », with its accent.
    @Test func anEditIsEditionWithItsAccent() throws {
        let link = url("https://forum.hardware.fr/message.php?config=hfr.inc&cat=6&post=9900001&numreponse=9910000006&page=1&p=1")
        let target = try #require(EditTarget(link: link, post: 9_910_000_006, topic: TopicID(category: .forum(6), topic: 9_900_001)))
        #expect(title(.edit(target)) == "Édition")
    }

    /// `MainWindow.swift:908`.
    @Test func aNewTopicIsNouvSujet() {
        #expect(title(.newTopic(newTopicTarget)) == "Nouv. Sujet")
    }

    /// `MessagesView.swift:4313-4318`: the pseudo trimmed, « Nouv. MP » without one (the MP list's button, `R13a`).
    @Test(arguments: [("user1", "MP à user1"), ("%20user1%20", "MP à user1"), ("", "Nouv. MP"), ("%20", "Nouv. MP")])
    func aNewMessageNamesItsRecipient(recipient: String, expected: String) throws {
        #expect(title(try newMessage(to: recipient)) == expected)
    }

    /// The title names who the composer was opened for: typing in « Destinataire » does not change it.
    @Test func typingARecipientKeepsTheTitle() async throws {
        let model = ReplyComposerModel(
            composing: try newMessage(to: ""), services: ComposerFixture.services(poster: ScriptedPoster([]))
        )
        await model.start()
        model.update(recipient: "user2")
        #expect(model.recipient == "user2")
        #expect(model.title == "Nouv. MP")
    }
}
