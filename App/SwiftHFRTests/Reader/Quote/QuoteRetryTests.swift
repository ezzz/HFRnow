import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// « Réessayer » after a failed quote or forum reply, as legacy's alert (`MessagesView.swift:5511-5520` @ 87fe0d1c, #1722).
@MainActor
struct QuoteRetryTests {
    private let prefill = "[quotemsg=100,13,900001]Bonjour tout le monde[/quotemsg]\n"

    private func reader(
        quoter: ScriptedQuoter, pages: @escaping @Sendable (ReaderTarget) -> ReaderPage = { _ in quotablePage() }
    ) async -> TopicReaderModel {
        let model = TopicReaderModel(
            target: ReaderTarget(source: .topic(readerTopic)), title: "Sujet", source: FakeTopicPages { pages($0) }
        )
        model.quoting = quoter
        await model.onAppear()
        return model
    }

    @Test func retryingAFailedQuoteQuotesTheSameMessageAgain() async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.failure(.form(.network(.offline))))
        let model = await reader(quoter: quoter)
        await model.quoteMessage(post: 101)
        let failure = try #require(model.quoteFailure)
        model.quoteFailure = nil // the alert closes before its button acts
        quoter.scriptQuote(.success(prefill))
        await model.retryQuote(failure.retry)
        #expect(quoter.quoteLinks == [quoteLink(101), quoteLink(101)])
        #expect(model.pendingReply?.quote?.text == prefill)
        #expect(model.quoteFailure == nil)
    }

    @Test func aRetryThatFailsOffersToTryAgain() async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.failure(.form(.network(.offline))))
        let model = await reader(quoter: quoter)
        await model.quoteMessage(post: 100)
        let first = try #require(model.quoteFailure)
        model.quoteFailure = nil
        await model.retryQuote(first.retry)
        #expect(model.quoteFailure?.retry == first.retry)
        #expect(model.pendingReply == nil)
    }

    @Test func retryingAFailedSelectionQuoteKeepsTheSelection() async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.failure(.form(.network(.timedOut))))
        let model = await reader(quoter: quoter)
        let token = try #require(model.document?.token)
        await model.quoteSelection(post: 100, text: "tout le monde", bold: true, token: token)
        let failure = try #require(model.quoteFailure)
        #expect(failure.title == "Citation impossible")
        model.quoteFailure = nil
        quoter.scriptQuote(.success(prefill))
        await model.retryQuote(failure.retry)
        #expect(model.pendingReply?.quote?.text == "[quotemsg=100,13,900001]Bonjour [b]tout le monde[/b][/quotemsg]\n")
    }

    /// Legacy retries the link (`MessagesView.swift:5513-5515`): a page turned while the alert was coming changes nothing.
    @Test(arguments: [nil, "tout le monde"])
    func aRetryStillQuotesTheMessageAfterThePageChanged(passage: String?) async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.failure(.form(.network(.timedOut))))
        let model = await reader(quoter: quoter) { target in
            var page = quotablePage(numbers: target.page == 2 ? [200, 201] : [100, 101])
            page.maxPage = 2
            page.currentPage = target.page
            return page
        }
        let token = try #require(model.document?.token)
        if let passage {
            await model.quoteSelection(post: 100, text: passage, bold: false, token: token)
        } else {
            await model.quoteMessage(post: 100)
        }
        let failure = try #require(model.quoteFailure)
        model.quoteFailure = nil
        await model.goToPage(2)
        try #require(model.page?.messages.contains { $0.numreponse == 100 } == false)
        quoter.scriptQuote(.success(prefill))
        await model.retryQuote(failure.retry)
        #expect(quoter.quoteLinks == [quoteLink(100), quoteLink(100)])
        let narrowed = "[quotemsg=100,13,900001]tout le monde[/quotemsg]\n"
        #expect(model.pendingReply?.quote?.text == (passage == nil ? prefill : narrowed))
    }

    /// The page shown now has no answer form: the retry has nowhere to go, and says so.
    @Test func aRetryWithoutAnAnswerFormSaysSo() async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.failure(.form(.network(.timedOut))))
        let model = await reader(quoter: quoter) { target in
            var page = quotablePage(answerURL: target.page == 2 ? nil : replyFormURL)
            page.maxPage = 2
            page.currentPage = target.page
            return page
        }
        await model.quoteMessage(post: 100)
        let failure = try #require(model.quoteFailure)
        model.quoteFailure = nil
        await model.goToPage(2)
        await model.retryQuote(failure.retry)
        #expect(quoter.quoteLinks == [quoteLink(100)])
        #expect(model.menuFeedback == TopicReaderModel.retryUnavailable)
    }

    /// A quote never goes into another topic's reply.
    @Test func aRetryForAnotherTopicIsNotRun() async {
        let quoter = ScriptedQuoter()
        let model = await reader(quoter: quoter)
        let other = TopicID(category: readerTopic.category, topic: readerTopic.topic + 1)
        await model.retryQuote(.quote(QuoteRequest(actions: MessageActions(quoteURL: quoteLink(100)), pageURL: nil, topic: other)))
        #expect(quoter.quoteLinks.isEmpty)
        #expect(model.pendingReply == nil)
        #expect(model.menuFeedback == TopicReaderModel.retryUnavailable)
    }

    @Test func aRetryUnderAnotherComposerSaysSo() async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.failure(.noQuote))
        let model = await reader(quoter: quoter)
        await model.quoteMessage(post: 100)
        let failure = try #require(model.quoteFailure)
        model.quoteFailure = nil
        model.composer(.edit, isOpen: true)
        await model.retryQuote(failure.retry)
        #expect(quoter.quoteLinks == [quoteLink(100)])
        #expect(model.menuFeedback == TopicReaderModel.replyDropped)
    }

    /// « Répondre comme le forum » fetches HFR's form first, as legacy: a failure opens nothing.
    @Test func aFailedForumReplyOpensNothingAndRetriesTheSameReply() async throws {
        let quoter = ScriptedQuoter(selected: [100])
        quoter.scriptSelection(.failure(.form(.network(.offline))))
        let model = await reader(quoter: quoter)
        await model.requestReply(.forum)
        #expect(model.pendingReply == nil)
        let failure = try #require(model.quoteFailure)
        #expect(failure.title == "Réponse impossible")
        model.quoteFailure = nil
        quoter.scriptSelection(.success("blocs"))
        await model.retryQuote(failure.retry)
        #expect(quoter.selectionLinks == [replyFormURL, replyFormURL])
        #expect(model.pendingReply?.quote?.text == "blocs")
    }

    /// The « … » menu's « Répondre » is legacy's forum reply, whatever « Bouton + » says (`MessagesView.swift:5589` @ 87fe0d1c).
    @Test func theOverflowReplyFailsAsTheForumOne() async {
        let quoter = ScriptedQuoter(selected: [100])
        quoter.scriptSelection(.failure(.otherTopic))
        let model = await reader(quoter: quoter)
        model.overflowReply(behavior: .hidden, hasComposer: true).action()
        await until { model.quoteFailure != nil || model.pendingReply != nil }
        #expect(model.quoteFailure?.retry == .reply(.forum))
        #expect(model.pendingReply == nil)
    }

    /// A composer opened while the quote was fetched: no alert can show under it, the short message stays.
    @Test func aQuoteFailingUnderAnotherComposerShowsNoAlert() async {
        let gate = ReaderGate()
        let quoter = ScriptedQuoter(gate: gate)
        quoter.scriptQuote(.failure(.noQuote))
        let model = await reader(quoter: quoter)
        let quoting = Task { await model.quoteMessage(post: 100) }
        await gate.untilArrived()
        model.composer(.privateMessage, isOpen: true)
        await gate.open()
        await quoting.value
        #expect(model.quoteFailure == nil)
        #expect(model.menuFeedback == ComposerMessages.quote(.noQuote))
    }
}
