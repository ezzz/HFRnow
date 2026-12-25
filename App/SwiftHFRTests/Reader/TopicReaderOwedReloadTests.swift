import Foundation
import HFRClient
import HFRModels
@testable import SwiftHFR
import Testing

/// Issue #908, after #950: the reload a write still owes (`owedFollowUp`) runs when the last composer closes only while it
/// is still owed and the reader can run it (on screen, nothing loading, no composer open).
@MainActor
struct TopicReaderOwedReloadTests {
    typealias Kind = TopicReaderWriteFollowUpTests.Kind

    /// A reader on `page` whose confirmed edit's reload a disappearance stopped: the page at its second message is owed, the
    /// reader is off screen, and every later request is answered at once with that page.
    private func owingAnEdit(_ thread: Kind, onPage page: Int = 2) async -> FollowUpFixture {
        let fixture = await followUpFixture(thread, onPage: page)
        let gate = ReaderGate()
        fixture.pages.handler = { target in
            await gate.wait()
            return followUpPage(thread, target.page, text: "after-edit")
        }
        let post = page * 100 + 1
        let close = Task { await fixture.writes.editorDidClose(.sent(TopicReaderWriteFollowUpTests.edited), post: post) }
        await gate.untilArrived()
        fixture.reader.viewDidDisappear(viewer: 1)
        await gate.open()
        await close.value
        return fixture
    }

    /// The stale edit reload must not cancel a reply's (finding 1 of #950 round 3). The reader comes back under an open
    /// reply composer with an edit's reload owed, and the reply is sent: the last composer closing queues the owed task,
    /// and the reply's reload starts before that task runs (it starts in this very turn, the task only after a suspension).
    /// The task finds a newer reload owed and a load running, and does nothing: the reader ends at the reply.
    @Test(arguments: Kind.allCases)
    func aStaleOwedEditDoesNotCancelTheReplysReload(_ thread: Kind) async throws {
        let fixture = await owingAnEdit(thread, onPage: 3)
        fixture.reader.composer(.reply, isOpen: true)
        await fixture.reader.onAppear(viewer: 1)
        #expect(fixture.reader.owedFollowUp == .page(message: 301))
        fixture.pages.handler = { target in followUpPage(thread, target.page, text: "the-reply") }
        fixture.reader.composer(.reply, isOpen: false)
        await fixture.reader.composerDidClose(.sent(replyConfirmed))
        await fixture.reader.owedTask?.value
        #expect(fixture.pages.requests.map(\.page) == [3, 3, 3])
        #expect(fixture.reader.document?.keepsScrollPosition == true, "the reply's reload, not the edit's")
        #expect(try #require(fixture.reader.document).html.contains("the-reply"))
        #expect(fixture.reader.owedFollowUp == nil)
    }

    /// A composer closing while the reader is off screen runs nothing: the reload stays owed for the screen's return.
    @Test(arguments: Kind.allCases)
    func aComposerClosingOffScreenLeavesTheReloadOwed(_ thread: Kind) async {
        let fixture = await owingAnEdit(thread)
        fixture.reader.composer(.edit, isOpen: true)
        fixture.reader.composer(.edit, isOpen: false)
        await fixture.reader.owedTask?.value
        #expect(fixture.pages.requests.count == 2)
        #expect(fixture.reader.owedFollowUp == .page(message: 201))
        await fixture.reader.onAppear(viewer: 1)
        #expect(fixture.pages.requests.count == 3)
        #expect(fixture.reader.owedFollowUp == nil)
    }

    /// A composer closing while the owed reload already runs starts no second one, which would cancel the first and ask
    /// the page again.
    @Test(arguments: Kind.allCases)
    func aComposerClosingWhileTheOwedReloadRunsStartsNoOther(_ thread: Kind) async throws {
        let fixture = await owingAnEdit(thread)
        fixture.reader.composer(.reply, isOpen: true)
        await fixture.reader.onAppear(viewer: 1)
        let gate = ReaderGate()
        let pages = fixture.pages
        // Only the owed reload (the third request) waits: a second one would not, so the test cannot hang on it.
        pages.handler = { target in
            if pages.requests.count == 3 { await gate.wait() }
            return followUpPage(thread, target.page, text: "after-edit")
        }
        fixture.reader.composer(.reply, isOpen: false)
        let first = try #require(fixture.reader.owedTask)
        await gate.untilArrived()
        #expect(fixture.reader.isLoading)
        fixture.reader.composer(.edit, isOpen: true)
        fixture.reader.composer(.edit, isOpen: false)
        if let second = fixture.reader.owedTask, second != first { await second.value }
        await gate.open()
        await first.value
        #expect(fixture.pages.requests.count == 3)
        #expect(try #require(fixture.reader.document).html.contains("after-edit"))
        #expect(fixture.reader.owedFollowUp == nil)
    }
}
