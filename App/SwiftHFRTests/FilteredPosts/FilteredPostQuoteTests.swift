import Foundation
import HFRClient
import HFRModels
import HFRParsing
@testable import SwiftHFR
import Testing

/// #2031: « Citer » on a filtered post (`openTextQuoteComposer`, `MessagesView.swift:4264-4298` @ 87fe0d1c): a visitor's page has no answer
/// form, so the reply goes through the quote link. Scripted doubles only: nothing reaches the forum.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct FilteredPostQuoteTests {
    private let prefill = "[quotemsg=301,1,900001]Bonjour tout le monde[/quotemsg]\n"

    private func reader(_ quoter: ScriptedQuoter?, pages: FakeTopicPages = FakeTopicPages()) async throws -> TopicReaderModel {
        let reader = filteredReader(try await filterMode(FakeFilteredSource { _, _, _ in filteredBatch(start: 6, end: 6) }), pages: pages)
        reader.quoting = quoter
        reader.install(MessageActionRegistry(reader.quoteHandlers(announce: { _ in })))
        await reader.onAppear()
        return reader
    }

    private func quoter() -> ScriptedQuoter {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.success(prefill))
        return quoter
    }

    @Test func aFilteredPostIsQuotedIntoAReplyThroughItsQuoteLink() async throws {
        let quoter = quoter()
        let reader = try await reader(quoter)
        #expect(reader.replyTarget == nil && reader.canQuote && reader.offersSelectionQuote)
        reader.requestMenu(post: 301, source: .message, token: try #require(reader.document?.token))
        let menu = try #require(reader.presentedMenu)
        #expect(menu.entries.contains(.quote))
        await reader.perform(.quote, in: menu)
        #expect(quoter.quoteLinks == [quoteLink(301)])
        let request = try #require(reader.takePendingReply())
        #expect(request.quote == ReplyQuote(text: prefill))
        #expect(request.target == ReplyTarget(formURL: quoteLink(301), topic: filterTopic))
    }

    /// The composer that opens is the reader's: one send, through the quote link; an answer without HFR's sentence keeps the text.
    @Test func theComposerPostsOnceThroughThatLinkAndKeepsTheTextOnAFailure() async throws {
        let reader = try await reader(quoter())
        await reader.quoteMessage(post: 301)
        let request = try #require(reader.takePendingReply())
        let poster = ScriptedPoster([.failure(.unconfirmed(.unrecognizedAnswer(message: nil))), .success(replyConfirmed)])
        let composer = ReplyComposerModel(
            target: try #require(request.target), services: ComposerFixture.services(poster: poster), quote: request.quote
        )
        await composer.start()
        let text = composer.text
        #expect(text.contains("[quotemsg=301,1,900001]"))
        await composer.send()
        #expect(composer.closeReason == nil && composer.toast?.isSuccess == false && composer.text == text)
        #expect(poster.calls.map(\.formURL) == [quoteLink(301)], "never sent again by itself")
    }

    @Test func aSelectionOfAFilteredPostIsQuotedToo() async throws {
        let reader = try await reader(quoter())
        let token = try #require(reader.document?.token)
        await reader.quoteSelection(post: 301, text: "tout le monde", bold: false, token: token)
        let request = try #require(reader.pendingReply)
        #expect(request.quote?.text == QuoteSelectionFormatter.format(prefill, selection: "tout le monde", bold: false))
        #expect(request.target?.formURL == quoteLink(301))
    }

    @Test func aFailedQuoteCanBeTriedAgainWithoutAnAnswerForm() async throws {
        let quoter = ScriptedQuoter()
        quoter.scriptQuote(.failure(.form(.network(.offline))))
        let reader = try await reader(quoter)
        await reader.quoteMessage(post: 301)
        let failure = try #require(reader.quoteFailure)
        reader.quoteFailure = nil
        quoter.scriptQuote(.success(prefill))
        await reader.retryQuote(failure.retry)
        #expect(quoter.quoteLinks == [quoteLink(301), quoteLink(301)])
        #expect(reader.pendingReply?.target?.formURL == quoteLink(301))
    }

    /// « Répondre » and the multi-quote need the page's own answer form.
    @Test func thereIsNoPlainReplyNorMultiQuote() async throws {
        let quoter = quoter()
        let reader = try await reader(quoter)
        await reader.requestReply(.forum)
        #expect(reader.pendingReply == nil && quoter.selectionLinks.isEmpty)
        reader.requestMenu(post: 301, source: .message, token: try #require(reader.document?.token))
        #expect(reader.presentedMenu?.entries == [.quote])
    }

    @Test func loggedOutNothingIsOffered() async throws {
        let reader = try await reader(nil)
        #expect(!reader.canQuote && !reader.offersSelectionQuote)
        await reader.quoteMessage(post: 301)
        #expect(reader.pendingReply == nil)
    }

    /// A quote link, the page its post was read on, and whether it can hold a reply.
    struct OwnLink: Sendable {
        let link: String
        var served: String?
        var accepted = false
    }

    /// A link that leaves the forum or names another topic is never a reply's form; a rewritten one is read against its page (#1661).
    @Test(arguments: [
        OwnLink(link: "https://example.org/message.php?config=hfr.inc&cat=13&post=28563&numrep=301"),
        OwnLink(link: "https://forum.hardware.fr/message.php?config=hfr.inc&cat=13&post=1&numrep=301"),
        OwnLink(link: "https://forum.hardware.fr/hfr/Discussions/citer-28563-301-3-0.htm"),
        OwnLink(
            link: "https://forum.hardware.fr/hfr/Discussions/citer-28563-301-3-0.htm",
            served: "https://forum.hardware.fr/hfr/Discussions/pizza-sujet_28563_3.htm", accepted: true
        )
    ])
    func onlyTheTopicsOwnLinkIsAReplyForm(_ example: OwnLink) async throws {
        let (link, accepted) = (example.link, example.accepted)
        let post = FilteredPost(
            page: 3, block: MessageBlock(numreponse: 301, author: "auteur", dateText: "", contentHTML: "<p>texte</p>"), quotes: [],
            actions: MessageActions(quoteURL: url(link)), servedAt: example.served.map { url($0) }
        )
        let batch = FilteredPostsBatch(posts: [post], startPage: 3, endPage: 3, maxPage: 9, isFinished: false)
        let result = try await FilteredPostsModel.result(of: batch, topic: filterTopic, title: "Sujet", normalizer: PlainNormalizer())
        let reader = filteredReader(ReaderPostFilter(result: result, services: .unavailable))
        reader.quoting = quoter()
        await reader.onAppear()
        #expect(reader.canQuote == accepted)
        await reader.quoteMessage(post: 301)
        #expect(reader.pendingReply?.target?.formURL == (accepted ? url(link) : nil))
    }

    /// Legacy reloads only a last page after a reply (`:5120-5121`): the filtered posts stay under legacy's toast.
    @Test func aConfirmedReplyLeavesTheFilteredPosts() async throws {
        let pages = FakeTopicPages()
        let reader = try await reader(quoter(), pages: pages)
        await reader.composerDidClose(.sent(replyConfirmed))
        #expect(reader.replyConfirmation == ReplyComposerModel.sentToast)
        #expect(reader.showsFilteredBatch && pages.requests.isEmpty)
    }
}
