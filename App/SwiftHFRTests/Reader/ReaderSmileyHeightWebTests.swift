import Foundation
import HFRModels
import HFRNetwork
@testable import SwiftHFR
import Testing
import UIKit

/// #2091 in the real reader: a personal smiley is at most 45 px high, its proportions kept, as legacy
/// (`ObjCTopicHTMLRenderer.m:11` @ 87fe0d1c); any other picture keeps its size, one of the same folder posted with [img] included
/// (`LinkItem.m:105`).
@MainActor
@Suite(.serialized)
struct ReaderSmileyHeightWebTests: ReaderWebTesting {
    private static let perso = "https://forum-images.hardware.fr/images/perso/tall.gif"

    /// Every picture of the page is 30 × 90 px.
    private func tallPictureTransport() -> MockTransport {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let png = UIGraphicsImageRenderer(size: CGSize(width: 30, height: 90), format: format).pngData { context in
            context.fill(CGRect(x: 0, y: 0, width: 30, height: 90))
        }
        return MockTransport { request in
            HTTPResponse(statusCode: 200, headers: ["Content-Type": "image/png"], url: request.url, body: png)
        }
    }

    private func document(token: Int) -> ReaderDocument {
        let smiley = "<img class=\"smileycustom\" src=\"\(Self.perso)\" alt=\"[:tall]\" title=\"[:tall]\">"
        // What the parser writes for a personal smiley posted with [img]: the class, and the address as alt and title.
        let posted = "<img class=\"smileycustom\" src=\"\(Self.perso)\" alt=\"\(Self.perso)\" title=\"\(Self.perso)\">"
        let message = ReaderMessage(
            numreponse: 1, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil,
            content: MessageContent(
                html: "<p>texte \(smiley) \(posted)</p>", signatureHTML: "<br />sig \(smiley)"
            )
        )
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: [message])
        let html = TopicHTMLBuilder.document(for: page, token: token, options: ReaderRenderOptions(showsSignatures: true))
        return ReaderDocument(token: token, html: html, anchor: nil, keepsScrollPosition: false)
    }

    /// The text size changes the font only, as legacy's (`MessagesView.swift:671-683`): the cap stays 45 px.
    @Test(arguments: [100, 130])
    func aTallPersonalSmileyIsCappedAndAnotherPictureIsNot(percent: Int) async throws {
        let (controller, recorder) = makeController(transport: tallPictureTransport())
        controller.textScale = TextScale(percent: percent)
        controller.show(document(token: 1))
        #expect(await until { recorder.ready == [1] })
        let loaded = "return Array.from(document.querySelectorAll('.content img, .signature img'))"
            + ".filter((img) => img.naturalHeight === 90).length;"
        #expect(await until(async: { ((try? await self.evaluate(loaded, in: controller)) as? Int) == 3 }))
        let sizes = """
            return Array.from(document.querySelectorAll('.content img, .signature img'), (img) => {
                const box = img.getBoundingClientRect();
                return Math.round(box.width) + 'x' + Math.round(box.height);
            }).join(' ');
            """
        let seen = try await evaluate(sizes, in: controller) as? String
        #expect(seen == "15x45 30x90 15x45")
    }
}
