import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// #2084: a deleted message is drawn as legacy's, at half strength and with no note of ours (`LinkItem.m:41-43`, `.message.del`,
/// `style-liste-light.css:142-144` @ 87fe0d1c). Built from a `ReaderMessage` value: no captured page holds a deleted message (#123).
@MainActor
@Suite(.serialized)
struct ReaderDeletedMessageWebTests: ReaderWebTesting {
    private static let visibility = VisibilityPolicy(ownPseudo: "moi", blocklist: ["troll"], allowlist: ["ami"])

    private func message(_ number: Int, author: String, deleted: Bool = true, continuation: Bool = false) -> ReaderMessage {
        ReaderMessage(
            numreponse: number, author: author, isDeleted: deleted, isContinuation: continuation, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>texte</p>")
        )
    }

    private func html(_ messages: [ReaderMessage], token: Int) -> String {
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: messages)
        return TopicHTMLBuilder.document(for: page, token: token, options: ReaderRenderOptions(visibility: Self.visibility))
    }

    @Test(arguments: ["auteur", "moi", "ami", "Modération", "troll"])
    func theDocumentMarksTheMessageAndWritesNoNote(author: String) {
        let document = html([message(1, author: author)], token: 1)
        #expect(document.contains("<article class=\"message deleted"))
        #expect(!document.contains("Message supprimé"))
        #expect(!document.contains("deleted-note"))
    }

    @Test func theSheetDimsTheWholeMessageExceptABlockedOne() async {
        let messages = [
            message(1, author: "auteur"), message(2, author: "moi"), message(3, author: "ami"), message(4, author: "Modération"),
            message(5, author: "troll"), message(6, author: "auteur", continuation: true),
            message(7, author: "auteur", deleted: false)
        ]
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(ReaderDocument(token: 2, html: html(messages, token: 2), anchor: nil, keepsScrollPosition: false))
        guard await until({ recorder.ready == [2] }) else {
            Issue.record("the reader never got ready")
            return
        }
        let script = "return Array.from(document.querySelectorAll('article.message'), (a) => getComputedStyle(a).opacity).join(' ');"
        let opacities = (try? await evaluate(script, in: controller)) as? String
        #expect(opacities == "0.5 0.5 0.5 0.5 1 0.5 1")
        // Opened with ▼, the blocklisted message stays at full strength, as legacy (▼ only changes its height).
        let open = """
            document.querySelector('[data-blocked=open]').click();
            const blocked = document.querySelector('article.blocked');
            return blocked.classList.contains('open') + ' ' + getComputedStyle(blocked).opacity;
            """
        let opened = (try? await evaluate(open, in: controller)) as? String
        #expect(opened == "true 1")
    }
}
