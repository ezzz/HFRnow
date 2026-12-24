import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRParsing
@testable import SwiftHFR
import Testing

/// « Marquer non lu » and « Supprimer » in a conversation row's menu (#676, legacy `MPListView.swift:51-232, 527-575, 795-827`
/// @ 87fe0d1c). The writes are scripted or stop at the session check: nothing reaches HFR.
@MainActor @Suite(.timeLimit(.minutes(5)))
struct MessageRowActionsTests {
    /// A loaded list with what a test reads beside it.
    private struct Loaded {
        let model: MessageListModel
        let source: FakePrivateMessages
        let count: PrivateMessageCount
    }

    /// A loaded list of `threads`, its badge at 3.
    private func loaded(
        _ threads: [PrivateMessageThread], flags: FakeFlagWriter = FakeFlagWriter(), deleter: FakeThreadDeleter = FakeThreadDeleter()
    ) async -> Loaded {
        let source = FakePrivateMessages()
        source.handler = { _ in PrivateMessageListPage(threads: threads) }
        let count = PrivateMessageCount()
        count.record(3, ticket: count.ticket())
        let model = MessageListModel(
            source: source, isLoggedIn: { true }, topicPages: FakeTopicPages(), privateMessageCount: count,
            threadActions: MessageThreadActions(flags: TopicFlagActions(writer: flags), deleter: deleter)
        )
        await model.onAppear()
        return Loaded(model: model, source: source, count: count)
    }

    // MARK: What the menu offers

    @Test func markUnreadIsOfferedOnReadRowsOnlyAndDeleteOnEveryRow() async {
        let read = messageThread(7)
        let unread = messageThread(8, unread: true)
        let list = await loaded([read, unread])
        let model = list.model
        #expect(model.offersMarkUnread(read) && !model.offersMarkUnread(unread))
        #expect(model.offersDelete(read) && model.offersDelete(unread))
    }

    @Test func loggedOutNeitherIsOffered() {
        let model = MessageListModel(source: FakePrivateMessages())
        #expect(!model.offersMarkUnread(messageThread(7)) && !model.offersDelete(messageThread(7)))
        model.askToDelete(messageThread(7))
        #expect(model.pendingDeletion == nil)
    }

    // MARK: Marquer non lu

    /// The URL built from a captured row is the request `W18` sent and `RA1`'s own link, whatever page the conversation is at.
    @Test func theLinkBuiltFromACapturedRowIsTheOneOfTheConversation() async throws {
        let html = try #require(String(data: try LiveTopicPageSourceTests.capture("R13b-mp-list-after-mark-unread.html"), encoding: .utf8))
        let page = try PrivateMessageListParser.parse(
            html, pageURL: "https://forum.hardware.fr/forum1.php?config=hfr.inc&cat=prive&page=1"
        )
        let thread = try #require(page.threads.first { $0.summary.topicID?.topic == 3_207_033 })
        let writer = FakeFlagWriter()
        let actions = MessageThreadActions(flags: TopicFlagActions(writer: writer), deleter: FakeThreadDeleter())
        _ = await actions.markUnread(thread)
        let conversation = try #require(
            String(data: try LiveTopicPageSourceTests.capture("RA1-mp-thread-after-create.html"), encoding: .utf8)
        )
        let metadata = try TopicPageMetadataParser.parse(
            html: conversation, pageURL: "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=prive&post=3207033&page=1"
        )
        let link = try #require(metadata.markUnreadURL)
        #expect(writer.markedUnread == [link])
    }

    /// The live writer takes `TopicFlagFlow.markUnread`'s path: a session that never logged in stops at the session gate, which needs
    /// no request.
    @Test func theLiveWriterStopsAtTheSessionCheckWithoutARequest() async throws {
        let actions = TopicFlagActions(writer: LiveTopicFlagWriter(session: HFRSession()))
        let link = try #require(URL(string: "https://forum.hardware.fr/user/nonlu.php?config=hfr.inc&cat=prive&post=3207033&page=1"))
        let expected = TopicFlagActions.reason(for: .sessionNotConfirmed(.expired(.noIdentityCookie)))
        #expect(await actions.markUnread(link: link) == .failed(expected))
    }

    @Test func thePageIsTheTitleLinksAsLegacy() {
        #expect(MessageThreadActions.page(of: messageThread(7, pages: 12).summary) == 1)
        var summary = messageThread(7, pages: 12).summary
        summary.path = "/forum2.php?config=hfr.inc&cat=prive&post=7"
        #expect(MessageThreadActions.page(of: summary) == 12, "no page in the title link: the latest message's")
    }

    @Test func aConfirmedMarkShowsTheRowUnreadAndAddsOneToTheBadgeWithoutAReload() async {
        let thread = messageThread(7)
        let writer = FakeFlagWriter()
        let list = await loaded([thread], flags: writer)
        let model = list.model
        let source = list.source
        let count = list.count
        await model.markUnread(thread)
        #expect(model.isUnread(thread))
        #expect(count.latest == 4)
        #expect(source.requests == [1])
        #expect(model.rowActionFailure == nil && !model.isProcessing(thread))
        await model.markUnread(thread)
        #expect(writer.markedUnread.count == 1, "an unread row has nothing to send")
        await model.refresh()
        #expect(!model.isUnread(thread), "a later load shows what HFR holds")
    }

    @Test func aRowReadHereCanBeMarkedUnread() async {
        let thread = messageThread(7, unread: true)
        let list = await loaded([thread])
        let model = list.model
        let count = list.count
        model.markOpened(thread, page: 1, of: 1)
        #expect(count.latest == 2 && model.offersMarkUnread(thread))
        await model.markUnread(thread)
        #expect(model.isUnread(thread) && count.latest == 3)
    }

    @Test(arguments: [
        TopicFlagError.rejected(message: "Désolé, ce message ne vous est pas destiné"), .unconfirmed(.transport(.timedOut)),
        .sessionNotConfirmed(.expired(.noIdentityCookie)), .network(.offline)
    ])
    func aFailedMarkChangesNothingSaysWhyAndIsNotResent(error: TopicFlagError) async {
        let thread = messageThread(7)
        let writer = FakeFlagWriter()
        writer.unreadHandler = { (_) async throws(TopicFlagError) -> TopicFlagResult in throw error }
        let list = await loaded([thread], flags: writer)
        let model = list.model
        let count = list.count
        await model.markUnread(thread)
        #expect(!model.isUnread(thread) && count.latest == 3)
        #expect(model.rowActionFailure == TopicFlagActions.reason(for: error))
        #expect(writer.markedUnread.count == 1)
    }

    // MARK: Supprimer

    @Test func nothingIsSentBeforeTheQuestionIsAnswered() async {
        let deleter = FakeThreadDeleter()
        let thread = messageThread(7)
        let list = await loaded([thread], deleter: deleter)
        let model = list.model
        model.askToDelete(thread)
        #expect(model.pendingDeletion == thread)
        #expect(deleter.deleted.isEmpty)
        #expect(AlertTitles.deleteConversationQuestion == "Supprimer ce MP ?")
        model.pendingDeletion = nil
        #expect(deleter.deleted.isEmpty && model.visibleThreads == [thread])
    }

    @Test func aConfirmedDeleteRemovesTheRowClosesItsReaderAndTakesOneOffTheBadge() async {
        let deleter = FakeThreadDeleter()
        let deleted = messageThread(7, unread: true)
        let kept = messageThread(8)
        let list = await loaded([deleted, kept], deleter: deleter)
        let model = list.model
        let source = list.source
        let count = list.count
        model.selected = deleted
        await model.delete(deleted)
        #expect(deleter.deleted == [TopicID(category: .privateMessages, topic: 7)])
        #expect(model.visibleThreads == [kept])
        #expect(model.selected == nil)
        #expect(count.latest == 2)
        #expect(source.requests == [1])
    }

    @Test func deletingAReadConversationLeavesTheBadgeAndTheOpenReaderOfAnother() async {
        let deleted = messageThread(7)
        let open = messageThread(8)
        let list = await loaded([deleted, open])
        let model = list.model
        let count = list.count
        model.selected = open
        await model.delete(deleted)
        #expect(model.selected == open && count.latest == 3)
    }

    @Test(arguments: [
        MPThreadDeleteError.rejected(message: "Non"), .sessionNotConfirmed(.expired(.noIdentityCookie)), .sessionChanged,
        .missingToken, .notLoggedIn, .invalidThread, .network(.offline)
    ])
    func aRefusedDeleteKeepsTheRowAndSaysWhy(error: MPThreadDeleteError) async {
        let deleter = FakeThreadDeleter()
        deleter.handler = { (_) async throws(MPThreadDeleteError) -> MPThreadDeletion in throw error }
        let thread = messageThread(7, unread: true)
        let list = await loaded([thread], deleter: deleter)
        let model = list.model
        let source = list.source
        let count = list.count
        await model.delete(thread)
        #expect(model.visibleThreads == [thread] && count.latest == 3)
        #expect(model.rowActionFailure == MessageThreadActions.reason(for: error))
        #expect(deleter.deleted.count == 1)
        #expect(source.requests == [1])
    }

    /// The delete may have been done: the list is read again, the write is not sent again.
    @Test func anUnconfirmedDeleteReloadsTheListAndIsNeverResent() async {
        let deleter = FakeThreadDeleter()
        deleter.handler = { (_) async throws(MPThreadDeleteError) -> MPThreadDeletion in throw .unconfirmed(.transport(.timedOut)) }
        let thread = messageThread(7)
        let list = await loaded([thread], deleter: deleter)
        let model = list.model
        let source = list.source
        source.handler = { _ in PrivateMessageListPage(threads: []) }
        await model.delete(thread)
        #expect(source.requests == [1, 1])
        #expect(deleter.deleted.count == 1)
        #expect(model.visibleThreads.isEmpty)
        #expect(model.rowActionFailure?.contains("a pu être faite") == true)
    }

    @Test func aSecondDeleteWhileTheFirstRunsSendsNothing() async {
        let deleter = FakeThreadDeleter()
        let gate = CheckGate()
        deleter.handler = { (thread) async throws(MPThreadDeleteError) -> MPThreadDeletion in
            await gate.wait()
            return FakeThreadDeleter.confirmation(of: thread)
        }
        let thread = messageThread(7)
        let list = await loaded([thread], deleter: deleter)
        let model = list.model
        let first = gate.run { await model.delete(thread) }
        guard await gate.entered() else { Issue.record("The delete never left"); return }
        #expect(model.isProcessing(thread))
        await model.delete(thread)
        await model.markUnread(thread)
        await gate.open()
        await first.value
        #expect(deleter.deleted.count == 1)
        #expect(!model.isProcessing(thread) && model.visibleThreads.isEmpty)
    }

    /// A load that left before the delete still lists the conversation (LESSONS 57): the row does not come back.
    @Test func aLoadFromBeforeTheDeleteDoesNotBringTheRowBack() async {
        let thread = messageThread(7)
        let list = await loaded([thread])
        let model = list.model
        let source = list.source
        let gate = CheckGate()
        source.handler = { _ async throws(ListLoadError) -> PrivateMessageListPage in
            await gate.wait()
            return PrivateMessageListPage(threads: [thread])
        }
        let older = gate.run { await model.refresh() }
        guard await gate.entered() else { Issue.record("The refresh never asked for its page"); return }
        await model.delete(thread)
        await gate.open()
        await older.value
        #expect(model.visibleThreads.isEmpty)
    }

    /// The live deleter takes LOT-094's flow: a session that never logged in stops at its check, which needs no request.
    @Test func theLiveDeleterStopsAtTheSessionCheckWithoutARequest() async {
        let actions = MessageThreadActions(
            flags: TopicFlagActions(writer: FakeFlagWriter()), deleter: LiveMessageThreadDeleter(session: HFRSession())
        )
        let expected = MessageThreadActions.reason(for: .sessionNotConfirmed(.expired(.noIdentityCookie)))
        #expect(await actions.delete(messageThread(7)) == .failed(expected))
    }
}

/// A scripted deleter: records each delete and answers what its handler says; nothing reaches HFR.
final class FakeThreadDeleter: MessageThreadDeleting, @unchecked Sendable {
    private let lock = NSLock()
    private var sent: [TopicID] = []
    var handler: @Sendable (TopicID) async throws(MPThreadDeleteError) -> MPThreadDeletion = { FakeThreadDeleter.confirmation(of: $0) }

    /// Conversations whose delete was sent, in order.
    var deleted: [TopicID] { lock.withLock { sent } }

    func delete(_ thread: TopicID) async throws(MPThreadDeleteError) -> MPThreadDeletion {
        lock.withLock { sent.append(thread) }
        return try await handler(thread)
    }

    /// HFR's confirmation (`W64`).
    static func confirmation(of thread: TopicID) -> MPThreadDeletion {
        MPThreadDeletion(
            thread: thread, message: "Action effectuée avec succès",
            refreshURL: url("https://forum.hardware.fr/forum1.php?config=hfr.inc&cat=prive&page=1")
        )
    }
}

/// The writes of the rows' menus, scripted: HFR confirms each one.
func scriptedThreadActions() -> MessageThreadActions {
    MessageThreadActions(flags: TopicFlagActions(writer: FakeFlagWriter()), deleter: FakeThreadDeleter())
}
