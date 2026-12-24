import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// Issue #908: after a send HFR confirmed, the reader shows the result by itself, in a public topic and in a private
/// conversation alike (one reader, one write model for both): the edited message in place, or the reply on the last page, as
/// legacy's `reloadAfterPostedReply` (`MessagesView.swift:5120-5149` @ 87fe0d1c, #2032). Nothing is reloaded when the composer
/// closes without a send. A disappearance that stops that reload (`viewDidDisappear`) leaves it owed, and the screen coming back runs it.
@MainActor
struct TopicReaderWriteFollowUpTests {
    /// What the reader shows: a public topic or a private conversation (`cat=prive`).
    enum Kind: String, CaseIterable, Sendable {
        case topic
        case conversation
    }

    static let edited = PostingResult(
        action: .edit, message: "Votre message a été édité avec succès !",
        refreshURL: url("https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=prive&post=4242&page=2#t201"),
        refreshAnchor: "t201", postNumber: 201
    )

    // MARK: - Success

    /// A confirmed edit: the page on screen is asked again and opens at the edited message, which shows the new text.
    @Test(arguments: Kind.allCases)
    func aConfirmedEditShowsTheEditedTextAtTheMessage(_ thread: Kind) async throws {
        let fixture = await followUpFixture(thread, onPage: 2)
        fixture.pages.handler = { target in followUpPage(thread, target.page, text: "after-edit") }
        await fixture.writes.editorDidClose(.sent(Self.edited), post: 201)
        #expect(fixture.pages.requests.map(\.page) == [2, 2])
        #expect(fixture.reader.document?.anchor == 201)
        #expect(try #require(fixture.reader.document).html.contains("after-edit"))
        #expect(fixture.reader.replyConfirmation == "Hooray")
    }

    /// #2052: the message repeated at the top of the page can be edited too: the page opens at its top, where it is.
    @Test(arguments: Kind.allCases)
    func aConfirmedEditOfTheRepeatedMessageOpensThePageAtItsTop(_ thread: Kind) async throws {
        let fixture = await followUpFixture(thread, onPage: 2)
        var page = followUpPage(thread, 2, text: "own")
        page.messages[0].isContinuation = true
        let (served, repeated) = (page, page.messages[0].numreponse)
        fixture.pages.handler = { _ in served }
        await fixture.writes.editorDidClose(.sent(Self.edited), post: repeated)
        let document = try #require(fixture.reader.document)
        #expect(document.anchor == nil && !document.keepsScrollPosition && !document.opensAtEnd)
    }

    /// Page 3 of 3 of `thread` once a reply numbered 302 was added to it.
    nonisolated private static func pageWithReply(_ thread: Kind) -> ReaderPage {
        var page = followUpPage(thread, 3, text: "before")
        var reply = page.messages[1]
        reply.numreponse = 302
        reply.content = MessageContent(html: "<p>the-reply</p>")
        page.messages.append(reply)
        return page
    }

    /// A reply sent with the end of the last page in sight: the same page again, on the message that was the last, the new one
    /// under legacy's line. The page after it is asked for once, as after any refresh from the end (#1700).
    @Test(arguments: Kind.allCases)
    func aReplySentNearTheEndLandsOnTheFormerLastMessage(_ thread: Kind) async throws {
        let fixture = await followUpFixture(thread, onPage: 3)
        fixture.pages.handler = { _ in Self.pageWithReply(thread) }
        await fixture.reader.composerDidClose(.sent(replyConfirmed), nearPageEnd: true)
        await fixture.reader.probeTask?.value
        #expect(fixture.pages.requests.map(\.page) == [3, 3, 4])
        let document = try #require(fixture.reader.document)
        #expect(document.anchor == 301)
        #expect(!document.opensAtEnd)
        #expect(document.html.contains("the-reply"))
        #expect(document.html.contains("separator1"))
        #expect(fixture.reader.page?.currentPage == 3)
        #expect(fixture.reader.replyConfirmation == "Hooray")
    }

    /// Sent from higher up in the last page: the page is loaded again and does not move.
    @Test(arguments: Kind.allCases)
    func aReplySentFromHigherUpKeepsTheReadingPosition(_ thread: Kind) async throws {
        let fixture = await followUpFixture(thread, onPage: 3)
        fixture.pages.handler = { _ in Self.pageWithReply(thread) }
        await fixture.reader.composerDidClose(.sent(replyConfirmed), nearPageEnd: false)
        #expect(fixture.pages.requests.map(\.page) == [3, 3])
        let document = try #require(fixture.reader.document)
        #expect(document.anchor == nil)
        #expect(document.keepsScrollPosition)
        #expect(document.html.contains("separator1"))
        #expect(fixture.reader.probeTask == nil)
    }

    /// Sent from a page before the last one: nothing is asked and nothing moves, only the toast shows.
    @Test(arguments: Kind.allCases)
    func aReplySentFromAnotherPageMovesNothing(_ thread: Kind) async {
        let fixture = await followUpFixture(thread, onPage: 2)
        let token = fixture.reader.document?.token
        await fixture.reader.composerDidClose(.sent(replyConfirmed), nearPageEnd: true)
        #expect(fixture.pages.requests.map(\.page) == [2])
        #expect(fixture.reader.document?.token == token)
        #expect(fixture.reader.replyConfirmation == "Hooray")
        #expect(fixture.reader.owedFollowUp == nil)
    }

    /// The reply opened page 4: the reader stays on page 3, at its end since nothing newer is on it, and its pager names the new page,
    /// as legacy (`resolvedRestoration`, `MessagesView.swift:3713-3733` @ 87fe0d1c).
    @Test(arguments: Kind.allCases)
    func aReplyThatOpenedAPageOnlyLengthensThePager(_ thread: Kind) async {
        let fixture = await followUpFixture(thread, onPage: 3)
        fixture.pages.handler = { target in followUpPage(thread, target.page, maxPage: 4, text: "before") }
        await fixture.reader.composerDidClose(.sent(replyConfirmed), nearPageEnd: true)
        await fixture.reader.probeTask?.value
        #expect(fixture.pages.requests.map(\.page) == [3, 3])
        #expect(fixture.reader.page?.currentPage == 3)
        #expect(fixture.reader.page?.maxPage == 4)
        #expect(fixture.reader.document?.anchor == nil)
        #expect(fixture.reader.document?.opensAtEnd == true)
        #expect(fixture.reader.document?.keepsScrollPosition == false)
    }

    /// The reload failed: « Réessayer » asks for the same page at the same place.
    @Test func retryingAFailedReloadKeepsThePlace() async {
        let fixture = await followUpFixture(.topic, onPage: 3)
        fixture.pages.handler = { (_) async throws(ListLoadError) -> ReaderPage in throw .offline }
        await fixture.reader.composerDidClose(.sent(replyConfirmed), nearPageEnd: true)
        #expect(fixture.reader.error == .offline)
        fixture.pages.handler = { _ in Self.pageWithReply(.topic) }
        await fixture.reader.retry()
        #expect(fixture.pages.requests.map(\.page) == [3, 3, 3])
        #expect(fixture.reader.document?.anchor == 301)
    }

    // MARK: - No success

    /// A composer closed without a send (draft kept, discarded, or not saved) reloads nothing and owes nothing.
    @Test(arguments: Kind.allCases, [ReplyComposerModel.CloseReason.keptDraft, .discardedDraft, .closedWithoutSaving])
    func closingWithoutASendReloadsNothing(_ thread: Kind, _ reason: ReplyComposerModel.CloseReason) async {
        let fixture = await followUpFixture(thread, onPage: 2)
        await fixture.writes.editorDidClose(reason, post: 201)
        await fixture.reader.composerDidClose(reason)
        #expect(fixture.pages.requests.count == 1)
        #expect(fixture.reader.replyConfirmation == nil)
        #expect(fixture.reader.owedFollowUp == nil)
        await fixture.reader.onAppear(viewer: 1)
        fixture.reader.composer(.edit, isOpen: true)
        fixture.reader.composer(.edit, isOpen: false)
        #expect(fixture.reader.owedTask == nil)
        #expect(fixture.pages.requests.count == 1)
    }

    // MARK: - Interrupted

    /// The reload after a confirmed edit is stopped by the reader's disappearance (#908: the old text stayed, only the
    /// round arrow showed the edit). The screen coming back runs it, once.
    @Test(arguments: Kind.allCases)
    func anEditReloadStoppedByADisappearanceRunsWhenTheScreenComesBack(_ thread: Kind) async throws {
        let fixture = await followUpFixture(thread, onPage: 2)
        let gate = ReaderGate()
        fixture.pages.handler = { target in
            await gate.wait()
            return followUpPage(thread, target.page, text: "after-edit")
        }
        let close = Task { await fixture.writes.editorDidClose(.sent(Self.edited), post: 201) }
        await gate.untilArrived()
        fixture.reader.viewDidDisappear(viewer: 1)
        await gate.open()
        await close.value
        #expect(try #require(fixture.reader.document).html.contains("after-edit") == false)
        #expect(fixture.reader.owedFollowUp == .page(message: 201))
        await fixture.reader.onAppear(viewer: 1)
        #expect(fixture.pages.requests.map(\.page) == [2, 2, 2])
        #expect(fixture.reader.document?.anchor == 201)
        #expect(try #require(fixture.reader.document).html.contains("after-edit"))
        #expect(fixture.reader.owedFollowUp == nil)
        await fixture.reader.onAppear(viewer: 1)
        #expect(fixture.pages.requests.count == 3)
    }

    /// The same for a reply: the screen coming back shows the new message, at the place it was sent from.
    @Test(arguments: Kind.allCases)
    func aReplyReloadStoppedByADisappearanceRunsWhenTheScreenComesBack(_ thread: Kind) async throws {
        let fixture = await followUpFixture(thread, onPage: 3)
        let gate = ReaderGate()
        fixture.pages.handler = { target in
            await gate.wait()
            return target.page == 3 ? Self.pageWithReply(thread) : followUpPage(thread, 3, text: "before")
        }
        let close = Task { await fixture.reader.composerDidClose(.sent(replyConfirmed), nearPageEnd: true) }
        await gate.untilArrived()
        fixture.reader.viewDidDisappear(viewer: 1)
        await gate.open()
        await close.value
        #expect(try #require(fixture.reader.document).html.contains("the-reply") == false)
        #expect(fixture.reader.owedFollowUp == .reply(nearPageEnd: true))
        await fixture.reader.onAppear(viewer: 1)
        #expect(fixture.reader.document?.anchor == 301)
        #expect(try #require(fixture.reader.document).html.contains("the-reply"))
        #expect(fixture.reader.owedFollowUp == nil)
    }

    /// An owed reload never runs under an open composer (#653): it waits, still owed, and runs once the composer closes.
    @Test(arguments: Kind.allCases)
    func anOwedReloadWaitsForTheComposerToClose(_ thread: Kind) async throws {
        let fixture = await followUpFixture(thread, onPage: 2)
        let gate = ReaderGate()
        fixture.pages.handler = { target in
            await gate.wait()
            return followUpPage(thread, target.page, text: "after-edit")
        }
        let close = Task { await fixture.writes.editorDidClose(.sent(Self.edited), post: 201) }
        await gate.untilArrived()
        fixture.reader.viewDidDisappear(viewer: 1)
        await gate.open()
        await close.value
        fixture.reader.composer(.reply, isOpen: true)
        await fixture.reader.onAppear(viewer: 1)
        #expect(fixture.pages.requests.count == 2)
        #expect(fixture.reader.owedFollowUp == .page(message: 201))
        fixture.reader.composer(.reply, isOpen: false)
        await fixture.reader.owedTask?.value
        #expect(fixture.pages.requests.count == 3)
        #expect(try #require(fixture.reader.document).html.contains("after-edit"))
        #expect(fixture.reader.owedFollowUp == nil)
    }

    /// A newer load that delivers settles what a write owed: the screen coming back then reloads nothing more.
    @Test func aRefreshThatDeliversSettlesTheOwedReload() async {
        let fixture = await followUpFixture(.conversation, onPage: 2)
        let gate = ReaderGate()
        fixture.pages.handler = { target in
            await gate.wait()
            return followUpPage(.conversation, target.page, text: "after-edit")
        }
        let close = Task { await fixture.writes.editorDidClose(.sent(Self.edited), post: 201) }
        await gate.untilArrived()
        fixture.reader.viewDidDisappear(viewer: 1)
        await gate.open()
        await close.value
        await fixture.reader.refresh()
        #expect(fixture.reader.owedFollowUp == nil)
        let count = fixture.pages.requests.count
        await fixture.reader.onAppear(viewer: 1)
        #expect(fixture.pages.requests.count == count)
    }
}

/// A reader with the write model the view installs, and the pages it asks for.
struct FollowUpFixture {
    let reader: TopicReaderModel
    let writes: MessageWriteModel
    let pages: FakeTopicPages
}

/// A reader on page `number` of the thread, before any send, with the write model the view installs. A viewer is on
/// screen (the disappearance tests need one); the wait limit never fires, there is no web view to make a page ready.
@MainActor
func followUpFixture(_ thread: TopicReaderWriteFollowUpTests.Kind, onPage number: Int, maxPage: Int = 3) async -> FollowUpFixture {
    let pages = FakeTopicPages { target in followUpPage(thread, min(target.page, maxPage), maxPage: maxPage, text: "before") }
    let reader = TopicReaderModel(target: ReaderTarget(source: .topic(followUpTopic(thread)), page: number), source: pages)
    reader.waitClock = { _ in try await Task.sleep(for: .seconds(3_600)) }
    let writes = MessageWriteModel(reader: reader, services: ComposerFixture.services(poster: ScriptedPoster([])))
    await reader.onAppear(viewer: 1)
    return FollowUpFixture(reader: reader, writes: writes, pages: pages)
}

/// The thread `thread` stands for.
private func followUpTopic(_ thread: TopicReaderWriteFollowUpTests.Kind) -> TopicID {
    switch thread {
    case .topic: readerTopic
    case .conversation: TopicID(category: .privateMessages, topic: 4242)
    }
}

/// Page `number` of `maxPage` of `thread`, whose second message (`number * 100 + 1`) reads `text`.
func followUpPage(_ thread: TopicReaderWriteFollowUpTests.Kind, _ number: Int, maxPage: Int = 3, text: String) -> ReaderPage {
    var page = readerPage(page: number, maxPage: maxPage)
    page.topicID = followUpTopic(thread)
    page.messages[1].content = MessageContent(html: "<p>\(text)</p>")
    return page
}
