import Foundation
import HFRClient
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing

/// Quoting from the reader (LOT-086): what "Citer", the multi-quote toggle, "Citer extrait" / "Citer gras" and the reply button
/// hand to the composer, and what they never do.
@MainActor
struct TopicReaderQuoteTests {
    private let prefill = "[quotemsg=100,13,900001]Bonjour tout le monde[/quotemsg]\n"

    private func reader(
        quoter: ScriptedQuoter?, page: ReaderPage = quotablePage(), registered: Bool = true
    ) async -> TopicReaderModel {
        let model = TopicReaderModel(
            target: ReaderTarget(source: .topic(readerTopic)), title: "Sujet", source: FakeTopicPages { _ in page }
        )
        model.quoting = quoter
        if registered { model.install(MessageActionRegistry(model.quoteHandlers(announce: { _ in }))) }
        await model.onAppear()
        return model
    }

    // MARK: Citer

    @Test func quoteGivesTheEngineThePageItWasServedAt() async throws {
        let served = try #require(URL(string: "https://forum.hardware.fr/hfr/apple/unique-forum-released-sujet_1711_513.htm"))
        var page = quotablePage()
        page.pageURL = served
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.success(prefill))
        let model = await reader(quoter: quoter, page: page)
        await model.quoteMessage(post: 100)
        #expect(quoter.servedPages == [served])
    }

    @Test func quoteOpensTheComposerWithHFRsQuoteOfThatMessage() async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.success(prefill))
        let model = await reader(quoter: quoter)
        await model.quoteMessage(post: 100)
        #expect(quoter.quoteLinks == [quoteLink(100)])
        #expect(model.pendingReply?.quote == ReplyQuote(text: prefill, release: nil))
        #expect(quoter.releases.isEmpty)
    }

    @Test func aQuoteCarriesTheSelectionSoTheDraftItRestoresReleasesItOnceSent() async {
        // Messages 100 and 101 were selected and merged into a draft kept earlier; quoting 105 now must not strand them.
        let quoter = ScriptedQuoter(selected: [100, 101])
        quoter.scriptQuote(.success(prefill))
        let model = await reader(quoter: quoter, page: quotablePage(numbers: [100, 101, 105]))
        await model.quoteMessage(post: 105)
        #expect(model.pendingReply?.quote == ReplyQuote(text: prefill, release: QuoteRelease(token: quoteToken(100), numbers: [100, 101])))
    }

    @Test func aFailedQuoteOpensNothingAndSaysWhy() async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.failure(.noQuote))
        let model = await reader(quoter: quoter)
        await model.quoteMessage(post: 100)
        #expect(model.pendingReply == nil)
        let failure = try #require(model.quoteFailure)
        #expect(failure.title == "Citation impossible")
        #expect(failure.message == ComposerMessages.quote(.noQuote))
        #expect(model.menuFeedback == nil)
        #expect(!model.isLoadingQuote)
    }

    /// #2052: the message repeated at the top of a page is quoted through its own link; a message the page lacks is not.
    @Test func aRepeatedMessageIsQuotedAndOneThePageLacksIsNot() async {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.success(prefill))
        let model = await reader(quoter: quoter, page: quotablePage(numbers: [100, 101], continuation: 99))
        for post in [999, 99] { await model.quoteMessage(post: post) }
        #expect(quoter.quoteLinks == [quoteLink(99)])
    }

    @Test func aSecondTapDuringTheFirstReadOfTheSelectionStartsNoSecondFetch() async {
        let gate = ReaderGate()
        let quoter = ScriptedQuoter(selected: [100], numbersGate: gate)
        quoter.scriptSelection(.success("blocs"))
        let model = await reader(quoter: quoter)
        let first = Task { await model.requestReply(.forum) }
        await gate.untilArrived()
        #expect(model.isLoadingQuote)
        await model.requestReply(.forum)
        #expect(quoter.selectionLinks.isEmpty)
        await gate.open()
        await first.value
        #expect(quoter.selectionLinks == [replyFormURL])
        #expect(model.pendingReply?.quote?.text == "blocs")
    }

    @Test func aSecondQuoteWaitsForTheFirstOne() async throws {
        let gate = ReaderGate()
        let quoter = ScriptedQuoter(gate: gate)
        quoter.scriptQuote(.success(prefill))
        let model = await reader(quoter: quoter)
        let first = Task { await model.quoteMessage(post: 100) }
        await gate.untilArrived()
        #expect(model.isLoadingQuote)
        await model.quoteMessage(post: 101)
        #expect(quoter.quoteLinks == [quoteLink(100)])
        await gate.open()
        await first.value
        #expect(model.pendingReply?.quote?.text == prefill)
        #expect(!model.isLoadingQuote)
    }

    /// #1190: a composer opened while the quote was fetched (the author menu's MP): the late quote is dropped, and said.
    @Test func aQuoteLandingAfterAnotherComposerOpenedIsDropped() async throws {
        let gate = ReaderGate()
        let quoter = ScriptedQuoter(gate: gate)
        quoter.scriptQuote(.success(prefill))
        let model = await reader(quoter: quoter)
        let quoting = Task { await model.quoteMessage(post: 100) }
        await gate.untilArrived()
        model.composer(.privateMessage, isOpen: true)
        await gate.open()
        await quoting.value
        #expect(model.pendingReply == nil)
        #expect(model.menuFeedback == TopicReaderModel.replyDropped)
    }

    @Test func loggedOutThereIsNothingToQuoteWith() async {
        let model = await reader(quoter: nil)
        #expect(!model.canQuote)
        await model.quoteMessage(post: 100)
        #expect(model.pendingReply == nil)
    }

    @Test func aPageWithoutAnAnswerFormOffersNoQuote() async {
        let model = await reader(quoter: ScriptedQuoter(), page: quotablePage(answerURL: nil))
        #expect(!model.canQuote)
        await model.quoteMessage(post: 100)
        #expect(model.pendingReply == nil)
    }

    // MARK: Selection

    @Test func theSelectionAloneIsQuotedWithTheEnginesFormatter() async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.success(prefill))
        let model = await reader(quoter: quoter)
        let token = try #require(model.document?.token)
        await model.quoteSelection(post: 100, text: "tout le monde", bold: false, token: token)
        #expect(model.pendingReply?.quote == ReplyQuote(text: "[quotemsg=100,13,900001]tout le monde[/quotemsg]\n", release: nil))
    }

    @Test func theBoldSelectionQuotesTheWholeMessageWithThePassageInBold() async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.success(prefill))
        let model = await reader(quoter: quoter)
        let token = try #require(model.document?.token)
        await model.quoteSelection(post: 100, text: " tout le monde \n", bold: true, token: token)
        #expect(model.pendingReply?.quote?.text == "[quotemsg=100,13,900001]Bonjour [b]tout le monde[/b][/quotemsg]\n")
    }

    @Test func aSelectionOfAnotherDocumentIsDropped() async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.success(prefill))
        let model = await reader(quoter: quoter)
        let token = try #require(model.document?.token)
        await model.quoteSelection(post: 100, text: "tout", bold: false, token: token + 1)
        #expect(quoter.quoteLinks.isEmpty)
        #expect(model.pendingReply == nil)
    }

    // MARK: Multi-quote

    @Test func theToggleSelectsThenUnselectsAndShowsItsStateInTheMenu() async throws {
        let quoter = ScriptedQuoter()
        let model = await reader(quoter: quoter)
        let token = try #require(model.document?.token)
        await model.openMenu(post: 101, source: .message, token: token)
        #expect(model.presentedMenu?.entries.map(\.title) == ["Citer", "Citer ☐"])
        let context = try #require(model.presentedMenu?.context)
        #expect(await model.toggleQuoteSelection(context) == "Ajouté aux citations (1)")
        #expect(quoter.selected == [101])
        await model.openMenu(post: 101, source: .message, token: token)
        #expect(model.presentedMenu?.entries.map(\.title) == ["Citer", "Citer ☑"])
        #expect(await model.toggleQuoteSelection(context) == "Retiré des citations (0)")
        #expect(quoter.selected.isEmpty)
    }

    @Test func theToggleRunsFromTheMenuAndAnnouncesItsState() async throws {
        let quoter = ScriptedQuoter()
        let model = await reader(quoter: quoter, registered: false)
        var told: [String] = []
        model.install(MessageActionRegistry(model.quoteHandlers(announce: { told.append($0) })))
        let token = try #require(model.document?.token)
        await model.openMenu(post: 100, source: .message, token: token)
        let menu = try #require(model.presentedMenu)
        await model.perform(.quoteSelection(isSelected: false), in: menu)
        #expect(told == ["Ajouté aux citations (1)"] && model.toast == nil, "spoken by VoiceOver, nothing on screen as legacy (#2051)")
        #expect(quoter.selected == [100])
    }

    @Test func theMenuReadsTheSelectionAgainBeforeItOpens() async throws {
        // A reply sent since released message 101 behind the reader's back: the entry must not still show it selected.
        let quoter = ScriptedQuoter()
        let model = await reader(quoter: quoter)
        let token = try #require(model.document?.token)
        _ = await quoter.toggle(quoteToken(101))
        await model.openMenu(post: 101, source: .message, token: token)
        #expect(model.presentedMenu?.entries.map(\.title) == ["Citer", "Citer ☑"])
        _ = await quoter.toggle(quoteToken(101))
        await model.openMenu(post: 101, source: .message, token: token)
        #expect(model.presentedMenu?.entries.map(\.title) == ["Citer", "Citer ☐"])
    }

    @Test func loggedOutTheMenuOffersNeitherQuote() async throws {
        let model = await reader(quoter: nil)
        let token = try #require(model.document?.token)
        await model.openMenu(post: 100, source: .message, token: token)
        #expect(model.presentedMenu == nil)
    }

    // MARK: Reply button

    /// Legacy's quick reply (`openQuickReplyComposer`, `MessagesView.swift:4657-4669` @ 87fe0d1c, #2032): the draft as it is, with
    /// nothing fetched, even with messages selected; those the draft quotes are released once it is posted.
    @Test func theQuickReplyOpensTheDraftAsItIs() async {
        let quoter = ScriptedQuoter()
        let model = await reader(quoter: quoter)
        await model.requestReply(.quick)
        #expect(model.pendingReply != nil)
        #expect(model.pendingReply?.quote == nil)
        #expect(quoter.selectionLinks.isEmpty && quoter.answerLinks.isEmpty)

        let selected = ScriptedQuoter(selected: [100])
        let other = await reader(quoter: selected)
        await other.requestReply(.quick)
        let release = QuoteRelease(token: quoteToken(100), numbers: [100])
        #expect(other.pendingReply?.quote == ReplyQuote(text: "", source: .quickReply, release: release))
        #expect(selected.selectionLinks.isEmpty && selected.answerLinks.isEmpty)
    }

    /// Legacy's forum reply (`openForumReplyComposer`, `:4252-4262`): HFR's form, with the selected messages' quotes.
    @Test func theForumReplyCarriesTheSelectedQuotes() async throws {
        let quoter = ScriptedQuoter(selected: [101, 100])
        quoter.scriptSelection(.success("blocs"))
        let model = await reader(quoter: quoter)
        await model.requestReply(.forum)
        #expect(quoter.selectionLinks == [replyFormURL])
        let release = QuoteRelease(token: quoteToken(100), numbers: [101, 100])
        #expect(model.pendingReply?.quote == ReplyQuote(text: "blocs", source: .forumReply, release: release))
    }

    /// Without a selection the form is fetched all the same; what it holds, nothing, takes the draft's place.
    @Test func theForumReplyWithoutASelectionFetchesTheForm() async {
        let quoter = ScriptedQuoter()
        let model = await reader(quoter: quoter)
        await model.requestReply(.forum)
        #expect(quoter.answerLinks == [replyFormURL])
        #expect(quoter.selectionLinks.isEmpty)
        #expect(model.pendingReply?.quote == ReplyQuote(text: "", source: .forumReply))
    }

    /// A form that cannot be read opens nothing, under legacy's alert and its sentences for the reply form, not a citation's.
    @Test(arguments: [
        (PostingError.notLoggedIn, "Session expirée. Merci de vous reconnecter."),
        (.formUnavailable(message: "Sujet verrouillé"), "Impossible de charger le formulaire de réponse."),
        (.network(.httpStatus(code: 503, url: replyFormURL)), "Erreur serveur (503)."),
        (.network(.offline), URLError(.notConnectedToInternet).localizedDescription),
        (.network(.transport(code: URLError.cannotFindHost.rawValue)), URLError(.cannotFindHost).localizedDescription)
    ])
    func aForumReplyWhoseFormFailsOpensNothing(_ error: PostingError, _ sentence: String) async {
        let quoter = ScriptedQuoter()
        quoter.scriptAnswer(.failure(.form(error)))
        let model = await reader(quoter: quoter)
        await model.requestReply(.forum)
        #expect(model.pendingReply == nil)
        #expect(model.quoteFailure?.title == "Réponse impossible")
        #expect(model.quoteFailure?.message == sentence)
        #expect(model.quoteFailure?.retry == .reply(.forum))
    }

    /// The label of the draft on disk follows what opened over the reader last (legacy `activeComposerDraftSource`).
    @Test func theDraftsLabelFollowsTheLastComposer() async {
        let model = await reader(quoter: ScriptedQuoter())
        #expect(model.replyDraftSource == .quickReply)
        model.composer(.edit, isOpen: true)
        model.composer(.edit, isOpen: false)
        #expect(model.replyDraftSource == .archived)
        model.composer(.privateMessage, isOpen: true)
        #expect(model.replyDraftSource == .quickReply)
    }

    @Test func aPageWithoutAnAnswerFormHasNoReplyToOpen() async {
        let model = await reader(quoter: ScriptedQuoter(selected: [100]), page: quotablePage(answerURL: nil))
        await model.requestReply()
        #expect(model.pendingReply == nil)
    }

    @Test func theScreenTakesAPendingReplyOnce() async {
        let model = await reader(quoter: ScriptedQuoter())
        await model.requestReply()
        #expect(model.takePendingReply() != nil)
        #expect(model.takePendingReply() == nil)
        #expect(model.pendingReply == nil)
    }
}
