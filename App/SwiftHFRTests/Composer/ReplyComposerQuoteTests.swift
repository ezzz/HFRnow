import Foundation
import HFRClient
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// A quote in the reply composer (LOT-086): it takes the restored draft's place, which goes to the archived drafts, as legacy's
/// `replaceComposerDraft` (`MessagesView.swift:4365-4381` @ 87fe0d1c, #2032), and the multi-quote selection is released only once
/// HFR confirmed the reply that quotes it.
@MainActor
struct ReplyComposerQuoteTests {
    private let block = "[quotemsg=100,13,900001]Bonjour[/quotemsg]\n"
    private let selection = QuoteRelease(token: quoteToken(100), numbers: [100, 101])

    private func composer(
        quote: ReplyQuote?, poster: ScriptedPoster = ScriptedPoster([]),
        drafts: DraftStore = DraftStore(persistence: InMemoryDraftPersistence()), quoter: ScriptedQuoter = ScriptedQuoter(),
        target: ComposerTarget? = nil, previousSource: ArchivedDraftSource = .quickReply
    ) -> ReplyComposerModel {
        var services = ComposerFixture.services(poster: poster, drafts: drafts)
        services.quoting = quoter
        let model = ReplyComposerModel(
            composing: target ?? .reply(replyTarget), services: services, autosaveDelay: .seconds(60), quote: quote,
            previousSource: previousSource
        )
        model.successWait = { _ in }
        return model
    }

    @Test func aQuoteOpensAnEmptyDraftWithTheQuoteAsServed() async {
        let model = composer(quote: ReplyQuote(text: block))
        await model.start()
        #expect(model.text == block)
    }

    private func drafts(holding text: String, persistence: any DraftPersistence = InMemoryDraftPersistence()) async throws -> DraftStore {
        let drafts = DraftStore(persistence: persistence)
        try await drafts.save(text, subject: nil, for: replyTarget.draftContext, account: ComposerFixture.account)
        return drafts
    }

    private func archived(_ drafts: DraftStore) async -> [ArchivedDraft] {
        await drafts.archivedReplies(topic: replyTarget.topic, account: ComposerFixture.account)
    }

    @Test func aQuoteTakesTheDraftsPlaceAndTheDraftIsArchived() async throws {
        let drafts = try await drafts(holding: "Mon brouillon")
        let model = composer(quote: ReplyQuote(text: block), drafts: drafts)
        await model.start()
        #expect(model.text == block)
        #expect(await ComposerFixture.storedText(drafts) == block, "the quote is the draft at once")
        #expect(await archived(drafts).map(\.text) == ["Mon brouillon"])
        #expect(await archived(drafts).map(\.source) == [.quickReply])
        #expect(model.archivedDrafts.map(\.text) == ["Mon brouillon"])
        #expect(model.draftSource == .quote)
        #expect(!model.history.canUndo, "opening is no step of the history")
    }

    /// The forum's own reply without a selected message holds nothing: the draft goes to the archive all the same.
    @Test func theForumsReplyWithoutASelectionOpensEmptyAndArchivesTheDraft() async throws {
        let drafts = try await drafts(holding: "Mon brouillon")
        let model = composer(quote: ReplyQuote(text: "", source: .forumReply), drafts: drafts, previousSource: .quote)
        await model.start()
        #expect(model.text.isEmpty)
        #expect(await ComposerFixture.storedText(drafts) == nil)
        #expect(await archived(drafts).map(\.text) == ["Mon brouillon"])
        #expect(await archived(drafts).map(\.source) == [.quote], "labelled by where it came from")
        #expect(model.draftSource == .forumReply)
    }

    @Test func theSameTextOrABlankDraftArchivesNothing() async throws {
        for text in [block, " \n"] {
            let drafts = try await drafts(holding: text)
            let model = composer(quote: ReplyQuote(text: block), drafts: drafts)
            await model.start()
            #expect(model.text == block)
            #expect(await archived(drafts).isEmpty)
        }
    }

    /// The archive cannot be written: the draft stays on screen, the quote is not added and the warning shows.
    @Test func aDraftThatCannotBeArchivedStaysInTheEditor() async throws {
        let persistence = CountingDraftPersistence()
        let drafts = try await drafts(holding: "Précieux", persistence: persistence)
        persistence.failSaves(true)
        let model = composer(quote: ReplyQuote(text: block), drafts: drafts)
        await model.start()
        #expect(model.text == "Précieux")
        #expect(model.draftWarning != nil)
        #expect(model.draftSource == .quickReply)
    }

    /// The quick reply opens the draft as it is, even with messages selected.
    @Test func theQuickReplyLeavesTheDraftAlone() async throws {
        let drafts = try await drafts(holding: "Mon brouillon")
        let model = composer(quote: ReplyQuote(text: "", source: .quickReply, release: selection), drafts: drafts)
        await model.start()
        #expect(model.text == "Mon brouillon")
        #expect(await archived(drafts).isEmpty)
        #expect(model.draftSource == .quickReply)
    }

    @Test func noQuoteLeavesTheRestoredDraftAlone() async {
        let drafts = DraftStore(persistence: InMemoryDraftPersistence())
        try? await drafts.save("Mon brouillon", subject: nil, for: replyTarget.draftContext, account: ComposerFixture.account)
        let model = composer(quote: nil, drafts: drafts)
        await model.start()
        #expect(model.text == "Mon brouillon")
    }

    @Test func aPrivateMessageNeverTakesAQuote() async {
        let model = composer(quote: ReplyQuote(text: block, release: selection), target: .newPrivateMessage(newMessageTarget))
        await model.start()
        #expect(model.text.isEmpty)
    }

    // MARK: Release

    @Test func theSelectionIsReleasedOnlyAfterHFRConfirmedTheReply() async {
        let quoter = ScriptedQuoter(selected: [100, 101])
        let poster = ScriptedPoster([.success(replyConfirmed)])
        let model = composer(quote: ReplyQuote(text: block, release: selection), poster: poster, quoter: quoter)
        await model.start()
        model.update(text: block + "\nD'accord.")
        #expect(quoter.releases.isEmpty)
        await model.send()
        #expect(model.closeReason == .sent(replyConfirmed))
        #expect(quoter.releases == [ReleaseCall(release: selection, postedText: block + "\nD'accord.")])
    }

    @Test(arguments: [
        PostingError.rejected(message: "flood"),
        .notLoggedIn,
        .network(.offline),
        .unconfirmed(.transport(.timedOut)),
        .unconfirmed(.unrecognizedAnswer(message: nil))
    ])
    func everyOtherOutcomeKeepsTheSelection(_ failure: PostingError) async {
        let quoter = ScriptedQuoter(selected: [100, 101])
        let model = composer(
            quote: ReplyQuote(text: block, release: selection), poster: ScriptedPoster([.failure(failure)]), quoter: quoter
        )
        await model.start()
        await model.send()
        #expect(model.closeReason == nil)
        #expect(quoter.releases.isEmpty)
    }

    @Test func aRefusedLocalSendKeepsTheSelectionToo() async {
        let quoter = ScriptedQuoter(selected: [100])
        let poster = ScriptedPoster([.success(replyConfirmed)])
        let model = composer(quote: ReplyQuote(text: block, release: selection), poster: poster, quoter: quoter)
        await model.start()
        model.update(text: block + "😀")
        await model.send()
        #expect(poster.calls.isEmpty)
        #expect(quoter.releases.isEmpty)
    }

    @Test func aQuoteWithoutASelectionToReleaseReleasesNothing() async {
        let quoter = ScriptedQuoter(selected: [100])
        let poster = ScriptedPoster([.success(replyConfirmed)])
        let model = composer(quote: ReplyQuote(text: block), poster: poster, quoter: quoter)
        await model.start()
        await model.send()
        #expect(model.closeReason == .sent(replyConfirmed))
        #expect(quoter.releases.isEmpty)
    }

    @Test func aReplyWithoutAnyQuoteReleasesNothing() async {
        let quoter = ScriptedQuoter(selected: [100])
        let model = composer(quote: nil, poster: ScriptedPoster([.success(replyConfirmed)]), quoter: quoter)
        await model.start()
        model.update(text: "Salut")
        await model.send()
        #expect(model.closeReason == .sent(replyConfirmed))
        #expect(quoter.releases.isEmpty)
    }

    @Test func aTextSentTwiceAfterAFailureReleasesOnceOnTheConfirmedSend() async {
        let quoter = ScriptedQuoter(selected: [100, 101])
        let poster = ScriptedPoster([.failure(.network(.offline)), .success(replyConfirmed)])
        let model = composer(quote: ReplyQuote(text: block, release: selection), poster: poster, quoter: quoter)
        await model.start()
        await model.send()
        #expect(quoter.releases.isEmpty)
        await model.send()
        #expect(quoter.releases.count == 1)
    }
}
