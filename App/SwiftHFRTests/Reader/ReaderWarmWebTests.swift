import HFRModels
@testable import SwiftHFR
import Testing
import UIKit
import WebKit

/// #1507: the web view's content process, the scheme handler, the stylesheet and `reader.js` used to start only when the
/// fetched page was handed to the web view, after the request. A reader created with `warmsUp` loads a minimal document of the
/// app's own scheme at once, so they start during the request.
@MainActor
@Suite(.serialized)
struct ReaderWarmWebTests: ReaderWebTesting {
    /// The warm document's stylesheet was fetched and applied (`reader.css` sets `overflow-wrap: anywhere` on the body; the
    /// default is `normal`): the content process and the scheme handler are up. Not `cssRules`: the sheet is of another origin.
    private let styled = "return getComputedStyle(document.body).overflowWrap === 'anywhere';"

    /// A page of text messages, like a topic's page without pictures.
    private func textPage(token: Int, messages count: Int) -> ReaderDocument {
        let messages = (1...count).map { index in
            ReaderMessage(
                numreponse: index, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil,
                content: MessageContent(html: "<p>Message \(index), du texte sans image. Un deuxième morceau de phrase.</p>")
            )
        }
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: messages)
        return ReaderDocument(
            token: token, html: TopicHTMLBuilder.document(for: page, token: token), anchor: nil, keepsScrollPosition: false
        )
    }

    /// The test of the issue: while the page is still being fetched (no document yet), the scheme handler has already served
    /// `reader.css`. Before the change no scheme request happened before the document.
    @Test func aWarmedReaderHasServedItsStylesheetBeforeItHasAnyDocument() async throws {
        let (controller, recorder) = makeController(transport: imageTransport(), warmsUp: true)
        defer { recorder.window?.isHidden = true }
        #expect(await until({ controller.timeline.firstSchemeRequest != nil }), "no scheme request before a document")
        #expect(controller.document == nil)
        #expect(
            await until(async: { (try? await self.evaluate(self.styled, in: controller)) as? Bool == true }),
            "reader.css was not applied to the warm document"
        )
        // With no document the controller drops everything `reader.js` posts from the warm document; the page shown over it
        // is checked below (`ready == [1]`, nothing else).
        #expect(recorder.failed.isEmpty, "failed: \(recorder.failed)")
        #expect(controller.imageRequests.isEmpty)
    }

    /// A reader nobody warmed asks for nothing before its document.
    @Test func aReaderNotWarmedAsksForNothingBeforeItsDocument() async throws {
        let (controller, recorder) = makeController(transport: imageTransport(), warmsUp: false)
        defer { recorder.window?.isHidden = true }
        try await Task.sleep(for: .milliseconds(500))
        #expect(controller.timeline.firstSchemeRequest == nil)
    }

    /// The page handed over while the warm document is still loading, or long after it finished, is the one shown and the only
    /// one reported: the warm navigation counts for no document.
    @Test(arguments: [false, true])
    func aPageShownOverTheWarmDocumentIsReadyOnceAndShowsItsMessages(afterTheWarmDocument: Bool) async throws {
        let (controller, recorder) = makeController(transport: imageTransport(), warmsUp: true)
        defer { recorder.window?.isHidden = true }
        if afterTheWarmDocument {
            #expect(await until(async: { (try? await self.evaluate(self.styled, in: controller)) as? Bool == true }))
        }
        controller.show(textPage(token: 1, messages: 3))
        #expect(await until({ recorder.ready == [1] }, timeout: .seconds(120)), "ready: \(recorder.ready)")
        let shown = try await evaluate("return document.querySelectorAll('article.message').length;", in: controller)
        #expect((shown as? NSNumber)?.intValue == 3, "messages shown: \(String(describing: shown))")
        try await Task.sleep(for: .milliseconds(1500))
        #expect(recorder.ready == [1], "ready: \(recorder.ready)")
        #expect(recorder.failed.isEmpty, "failed: \(recorder.failed)")
    }

    /// The warm document has the page's policy and nothing remote or scripted, and its token is no document's.
    @Test func theWarmDocumentCarriesThePolicyAndNothingElse() {
        let html = TopicHTMLBuilder.warmDocument
        #expect(html.contains(TopicHTMLBuilder.contentSecurityPolicy))
        #expect(html.contains("\(TopicHTMLBuilder.scheme)://resource/reader.css"))
        #expect(!html.contains("<script"))
        #expect(!html.contains("http://") && !html.contains("https://"), "a remote URL") // `http-equiv` is a meta name
        #expect(html.contains("data-token=\"\(TopicHTMLBuilder.warmToken)\""))
        #expect(TopicHTMLBuilder.warmToken < 1, "the model's tokens count up from 1")
    }
}
