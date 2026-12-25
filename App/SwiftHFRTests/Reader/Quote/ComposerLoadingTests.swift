import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// #2051: legacy's notice while HFR's form of a quote, a reply or an edit loads (`ComposerPrefillMode.loadingLabel`,
/// `MessagesView.swift:2971-2985, 5358-5366` @ 87fe0d1c), and its end, however the load ends.
@MainActor
struct ComposerLoadingTests {
    private func reader(_ quoter: ScriptedQuoter) async -> TopicReaderModel {
        let model = TopicReaderModel(
            target: ReaderTarget(source: .topic(readerTopic)), title: "Sujet", source: FakeTopicPages { _ in quotablePage() }
        )
        model.quoting = quoter
        await model.onAppear()
        return model
    }

    @Test func theWordsAreLegacys() {
        #expect(ComposerLoading.quote.label == "Chargement de la citation...")
        #expect(ComposerLoading.forumReply.label == "Chargement de la réponse...")
        #expect(ComposerLoading.edit.label == "Chargement de l'edition...")
    }

    @Test func aQuoteSaysItLoadsUntilTheComposerIsAsked() async {
        let gate = ReaderGate()
        let quoter = ScriptedQuoter(gate: gate)
        quoter.scriptQuote(.success("cité"))
        let model = await reader(quoter)
        let quoting = Task { await model.quoteMessage(post: 100) }
        await gate.untilArrived()
        #expect(model.composerLoading == .quote)
        await gate.open()
        await quoting.value
        #expect(model.composerLoading == nil && model.pendingReply != nil)
    }

    @Test func aFailedQuoteAndAFailedReplyLeaveNoNotice() async {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.failure(.noQuote))
        quoter.scriptAnswer(.failure(.form(.notLoggedIn)))
        let model = await reader(quoter)
        await model.quoteMessage(post: 100)
        #expect(model.composerLoading == nil && model.quoteFailure != nil)
        model.quoteFailure = nil
        await model.requestReply(.forum)
        #expect(model.composerLoading == nil && model.quoteFailure != nil)
    }

    /// The task that quotes is cancelled, or another composer opened meanwhile: the notice goes with the load.
    @Test func aCancelledOrDroppedQuoteLeavesNoNotice() async {
        let gate = ReaderGate()
        let quoter = ScriptedQuoter(gate: gate)
        quoter.scriptQuote(.success("cité"))
        let model = await reader(quoter)
        let quoting = Task { await model.quoteMessage(post: 100) }
        await gate.untilArrived()
        quoting.cancel()
        model.composer(.privateMessage, isOpen: true)
        await gate.open()
        await quoting.value
        #expect(model.composerLoading == nil && !model.isLoadingQuote)
    }

    /// Nothing is fetched for a quick reply: nothing is said (`openQuickReplyComposer`, `:4657-4669`).
    @Test func aQuickReplySaysNothing() async {
        let gate = ReaderGate()
        let model = await reader(ScriptedQuoter(selected: [100], numbersGate: gate))
        let reply = Task { await model.requestReply(.quick) }
        await gate.untilArrived()
        #expect(model.isLoadingQuote && model.composerLoading == nil)
        await gate.open()
        await reply.value
        #expect(!model.isLoadingQuote)
    }
}
