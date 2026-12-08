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
        #expect(!html.contains("http"))
        #expect(html.contains("data-token=\"\(TopicHTMLBuilder.warmToken)\""))
        #expect(TopicHTMLBuilder.warmToken < 1, "the model's tokens count up from 1")
    }
}

/// The measure of #1507: from the document being handed to the web view to its ready report, after a simulated request of
/// 400 ms during which a warmed reader starts its content process. The numbers go to the log (`#1507 MEASURE`); no timing is
/// asserted, a loaded CI simulator is no judge. Simulator figures: the split is what is read, not the absolute time.
@MainActor
@Suite(.serialized)
struct ReaderWarmMeasureTests: ReaderWebTesting {
    private static let runs = 5
    private static let request = Duration.milliseconds(400)

    private func document() -> ReaderDocument {
        let messages = (1...40).map { index in
            ReaderMessage(
                numreponse: index, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil,
                content: MessageContent(html: "<p>Message \(index), du texte sans image. Un deuxième morceau de phrase.</p>")
            )
        }
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: messages)
        return ReaderDocument(
            token: 1, html: TopicHTMLBuilder.document(for: page, token: 1), anchor: nil, keepsScrollPosition: false
        )
    }

    /// Milliseconds from `show` to `ready`, after `request` since the web view was created.
    private func showToReady(warmsUp: Bool) async throws -> Double {
        let (controller, recorder) = makeController(transport: imageTransport(), warmsUp: warmsUp)
        defer { recorder.window?.isHidden = true }
        try await Task.sleep(for: Self.request)
        let start = ContinuousClock.now
        controller.show(document())
        let timeout = Duration.seconds(120)
        guard await until({ recorder.ready == [1] }, timeout: timeout) else { throw WaitTimeout(what: "ready", timeout: timeout) }
        let elapsed = (ContinuousClock.now - start).components
        return Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15
    }

    @Test func measureShowToReadyColdAndWarm() async throws {
        _ = try await showToReady(warmsUp: false) // the first web view of a run pays WebKit's own start: not counted
        var cold: [Double] = [], warm: [Double] = []
        for _ in 0..<Self.runs {
            cold.append(try await showToReady(warmsUp: false))
            warm.append(try await showToReady(warmsUp: true))
        }
        func median(_ values: [Double]) -> Double { values.sorted()[values.count / 2] }
        let report = "cold \(cold.map { Int($0) }) median \(Int(median(cold))) ms, "
            + "warm \(warm.map { Int($0) }) median \(Int(median(warm))) ms"
        print("#1507 MEASURE show to ready, 40 text messages, request 400 ms: \(report)")
        #expect(cold.count == Self.runs && warm.count == Self.runs)
    }
}
