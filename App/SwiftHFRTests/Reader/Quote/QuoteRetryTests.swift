import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// « Réessayer » after a failed quote or forum reply, as legacy's alert (`MessagesView.swift:5511-5520` @ 87fe0d1c, #1722).
@MainActor
struct QuoteRetryTests {
    private let prefill = "[quotemsg=100,13,900001]Bonjour tout le monde[/quotemsg]\n"

    private func reader(quoter: ScriptedQuoter) async -> TopicReaderModel {
        let model = TopicReaderModel(
            target: ReaderTarget(source: .topic(readerTopic)), title: "Sujet", source: FakeTopicPages { _ in quotablePage() }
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
