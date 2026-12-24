import Foundation
import HFRModels
import HFRParsing
import HFRStorage
import Observation

// Port of HFRswift/Swift/MPListView.swift (MPListViewModel; hasMultipleInterlocutors, :376-377) @ 2440d79.
// Differences: one page at a time (LOT-023, LOT-045), the group test is `PrivateMessageThread.isGroup`. One list, as legacy:
// the « Tous / MP / MP multiples » switch was removed by #1937 (parity reset, #1911).
/// State of the private message list (LOT-126): one page at a time, the conversation opened in the reader.
///
/// Same loading rules as the topic lists (one load at a time, rows kept while reloading or after a failure, refresh reloads
/// the page on screen). Logged out, nothing is requested: the list says a login is needed.
@MainActor
@Observable
final class MessageListModel: PagedList {
    let loader = ContentLoader<MessageListContent>()
    /// How many times a conversation was chosen, the open one included (`NavigationModel.selectionCount`, #1852).
    private(set) var selectionCount = 0
    /// Conversation chosen in the list, shown by the reader.
    var selected: PrivateMessageThread? {
        // Another conversation, or none, drops the reader and the ones its links pushed, so opening it again fetches the current
        // messages and never opens under a page a link had pushed (#1533).
        didSet {
            selectionCount += 1
            readerSlot.selectionChanged(to: selected?.id)
            conversationChanged(from: oldValue, to: selected) // Sends the flags reading moved (#858, #1727).
        }
    }

    /// Page of the last load that was asked for; a retry after a failure goes back to it.
    private(set) var requestedPage = 1
    /// HFR's confirmation of the private message just sent (LOT-128) or of a conversation marked unread (LOT-127), shown
    /// until dismissed.
    private(set) var sentConfirmation: String? {
        didSet { confirmationDidChange() }
    }

    /// Clears a success confirmation by itself after `ConfirmationAutoDismiss.delay` (#864).
    let confirmationTimer = ConfirmationAutoDismiss()
    /// Why a "Marquer comme non lu" failed once its reader was gone; a reader on screen says it itself.
    var actionFailure: String?

    // The state of the rows' menu actions (#676), internal only so `MessageListModel+RowActions.swift` can hold the logic.
    /// The conversation the member asked to delete, until the question is answered.
    var pendingDeletion: PrivateMessageThread?
    /// Why the last « Marquer non lu » or « Supprimer » of a row did not end as asked, in French.
    var rowActionFailure: String?
    /// Rows whose write is in flight: sent once, never twice.
    var processingThreads: Set<String> = []
    /// Threads HFR confirmed deleted, each with the number of the load that was the newest then: a load already running may still
    /// list them.
    var deletedThreads: [String: Int] = [:]
    /// The writes of the rows' menus; nil when logged out, which hides them.
    let threadActions: MessageThreadActions?

    /// MPStorage sync of the current account (LOT-130), for the group rows' flags; nil when logged out.
    let mpStorage: MPStorageSyncModel?
    /// The send of the flags moved in the conversation just left (tests await it); `MessageListModel+MPFlag.swift`.
    @ObservationIgnored var flagSend: Task<Void, Never>?
    /// The last page shown being recorded (`noteReached(_:in:)`); the next one and the send wait for it.
    @ObservationIgnored var reaching: Task<Void, Never>?
    /// The Messages badge's count, moved by one when a conversation is read or marked unread here (#762); nil in tests that
    /// do not need it.
    let privateMessageCount: PrivateMessageCount?
    /// Hands what page 1 shows to the notification ledger (LOT-140): its unread conversations when a list load applies, so the
    /// next background check does not notify what the member saw (a read or mark unread goes through `ledgerThread`). Nil in
    /// tests that do not need it.
    let ledgerSeen: (@Sendable (NotificationSummary) async -> Void)?
    /// Hands one conversation read here (mark nil) or marked unread here to the ledger, that conversation alone (#1006).
    let ledgerThread: (@Sendable (_ topic: Int, _ unread: UnreadThreadMark?) async -> Void)?

    private let source: any PrivateMessageSource
    private let isLoggedIn: @Sendable () async -> Bool
    /// Threads whose last page was shown, each with the number of the load that was the newest when it was opened. A load
    /// brings HFR's own state back only for the threads opened before it started.
    private var openedThreads: [String: Int] = [:]
    /// Threads HFR confirmed unread, each with the number of the load that was the newest then: the page on screen predates the
    /// write, so the row shows unread until a load that started after it answers (LESSONS 57). Not private: the row actions.
    var markedUnread: [String: Int] = [:]
    /// Loads started so far; tells a load that is still the newest from one that was superseded (not private: `suspendLoad`).
    var loadCount = 0
    /// The newest load is for a list the member sees, not only prefetched (`prefetch`).
    @ObservationIgnored private var loadIsShown = true
    /// The reader of the selected conversation (#1537), shared with the other lists that open their rows in a reader.
    let readerSlot: ReaderSlot<String>

    /// Creates the model; `isLoggedIn` is read when a load starts.
    init(
        source: any PrivateMessageSource,
        isLoggedIn: @escaping @Sendable () async -> Bool = { false },
        topicPages: any TopicPageSource = UnavailableTopicPages(),
        renderOptions: @escaping @Sendable () -> ReaderRenderOptions = { ReaderRenderOptions() },
        mpStorage: MPStorageSyncModel? = nil,
        privateMessageCount: PrivateMessageCount? = nil,
        ledgerSeen: (@Sendable (NotificationSummary) async -> Void)? = nil,
        ledgerThread: (@Sendable (_ topic: Int, _ unread: UnreadThreadMark?) async -> Void)? = nil,
        threadActions: MessageThreadActions? = nil
    ) {
        self.threadActions = threadActions
        self.ledgerSeen = ledgerSeen
        self.ledgerThread = ledgerThread
        self.mpStorage = mpStorage
        self.privateMessageCount = privateMessageCount
        self.source = source
        self.isLoggedIn = isLoggedIn
        readerSlot = ReaderSlot(topicPages: topicPages, renderOptions: renderOptions)
    }

    /// The rows of the page on screen, every conversation in page order (legacy's one list, `MPListView.swift` @ 87fe0d1c), less the
    /// ones deleted here since it was read.
    var visibleThreads: [PrivateMessageThread] { (loader.value?.threads ?? []).filter { deletedThreads[$0.id] == nil } }

    /// Messages without an account: legacy's prompt (`MPListView.swift:588` @ 87fe0d1c, `if !isLoggedIn`); nil once the list is
    /// loaded for an account, and while an account is current. Same account states as Favoris (`SignInPrompt.make`).
    func signInPrompt(current: AccountRow?) -> SignInPrompt? {
        guard case .signInRequired? = loader.value?.emptyReason else { return nil }
        return SignInPrompt.make(
            current: current, title: "Connectez-vous pour accéder aux MP", systemImage: "envelope.badge",
            loading: "vos messages privés"
        )
    }

    /// Page on screen; 1 before the first load.
    var currentPage: Int { loader.value?.page ?? 1 }
    /// Pages in the list and whether that is the real last page (`MessageListContent`); 1 and true before the first load.
    var pageCount: Int { loader.value?.pageCount ?? 1 }
    var pageCountIsExact: Bool { loader.value?.pageCountIsExact ?? true }
    var hasNext: Bool { loader.value?.hasNext ?? false }
    var isLoadingPage: Bool { loader.isLoading }

    /// The list became visible: first load, or a refresh, because reading a conversation elsewhere changes its unread state.
    /// Rows stay meanwhile.
    func onAppear() async {
        loadIsShown = true
        guard !loader.isLoading else { return }
        await load(page: loader.value == nil ? 1 : currentPage)
    }

    /// Loads page 1 in the background when nothing was loaded (`LaunchPrefetch`; legacy `ensureLoaded`, `MPListView.swift:307-311`
    /// @ 87fe0d1c). The member sees none of it, so nothing is recorded as seen, unless the list appears meanwhile.
    func prefetch() async {
        guard loader.value == nil, !loader.isLoading else { return }
        await load(page: 1, isShown: false)
    }

    /// Reloads the page on screen.
    func refresh() async { await load(page: currentPage) }

    /// A tap on a summary notification (LOT-140): page 1, where new conversations are, whatever page was on screen.
    func showFirstPage() async {
        selected = nil
        await load(page: 1)
    }

    /// Asks again for the last page that was asked for (after a failure).
    func retry() async { await load(page: requestedPage) }

    /// The shared moves (`PagedList`): every move is exactly the page asked for.
    func loadPage(_ page: Int, exact: Bool) async { await load(page: page) }

    /// Closes the readers the open conversation's links opened, keeping its reader and page (`RootModel.rootSwapped`).
    func closeLinkedReaders() {
        readerSlot.closeLinkedReaders()
    }

    /// The reader of `thread`: the same model while it stays selected, a new one (a new load) for another conversation.
    /// Nil when the row names no thread page.
    func reader(for thread: PrivateMessageThread) -> TopicReaderModel? {
        readerSlot.reader(id: thread.id, title: thread.summary.title, default: { defaultOpening(of: thread) })
    }

    private func defaultOpening(of thread: PrivateMessageThread) -> TopicOpening? {
        openingTarget(of: thread).map { TopicOpening(target: $0.target, atLastMessage: $0.fromLatestMessage) }
    }

    /// Whether the detail column shows a reader for the selected conversation: one is chosen and its row names a thread page.
    /// `selected` alone is not that, as `reader(for:)` is nil for a row with no usable link, where the column shows
    /// `ReaderUnavailableView` (#1872).
    var selectedHasReader: Bool {
        guard let selected else { return false }
        return readerSlot.hasReader(id: selected.id, default: { defaultOpening(of: selected) })
    }

    /// Opens `thread` at `opening` (a row menu's "Première page", "Dernière page", "Page numéro…", #1311): a new reader, even
    /// for the conversation on screen.
    func open(_ thread: PrivateMessageThread, at opening: TopicOpening) {
        readerSlot.open(id: thread.id, at: opening)
        selected = thread
    }

    /// Where a row opens: the page of its latest message (legacy tap, `HFRMPViewController.m:255`), so a conversation with
    /// new messages shows them. MP rows carry no HFR flag link (`sujetCase5` is empty, `R13u1`). The reader then opens at the
    /// page's last message, as the link's `#bas` does in legacy (`OnlineMessagesTableViewController.m:1838,2050`). A row
    /// without a usable latest-message link opens like any topic row. A group row with a position opens there: the stored flag,
    /// whenever MP storage is on (legacy `HFRMPViewController.m:228-251`, `Common.swift:2738-2742` @ 87fe0d1c; #858, #1727).
    private func openingTarget(of thread: PrivateMessageThread) -> (target: ReaderTarget, fromLatestMessage: Bool)? {
        if let opening = positionOpening(of: thread) { return opening } // The flag's page, not the latest message (#858, #1727).
        if let last = thread.summary.lastPost?.path,
           let target = ReaderTarget(link: last, fallbackTopic: thread.summary.topicID) {
            return (target, true)
        }
        guard let target = ReaderTarget(opening: thread.summary) else { return nil }
        return (target, false)
    }

    /// The new-MP composer the page on screen links to (legacy `newTopic` on the MP list, `TopicsTableViewController.m:222-245`
    /// with `forumNewTopicUrl` read from `md_btn_new_topic`, `ObjCTopicListParser.m:133-135` @ 21173e77); nil before a load,
    /// logged out (no request, no page) or when the page has no such link.
    var newMessageTarget: NewMessageTarget? {
        loader.value?.newMessageURL.flatMap(NewMessageTarget.init(link:))
    }

    /// The new-MP sheet closed. After HFR's confirmation (`W10`: it names no thread and refreshes to the list), page 1 is
    /// reloaded and the thread opens when exactly one row of it bears the subject sent (`R13a`, the list after `W10`, shows
    /// the thread under that subject); otherwise the list stays. After an unconfirmed send, page 1 is reloaded so the user
    /// sees whether it went. Closing with or without the draft changes nothing.
    func newMessageDidClose(_ reason: ReplyComposerModel.CloseReason, subject: String) async {
        switch reason {
        case .sent(let result):
            sentConfirmation = result.message
            await load(page: 1)
            let sent = subject.trimmingCharacters(in: .whitespacesAndNewlines)
            guard loader.error == nil, let threads = loader.value?.threads else { return }
            let matches = threads.filter { $0.summary.title == sent }
            if matches.count == 1, let match = matches.first { selected = match }
        case .checkTopic:
            await load(page: 1)
        case .keptDraft, .discardedDraft, .closedWithoutSaving:
            break
        }
    }

    /// Hides the confirmation of the private message just sent.
    func clearSentConfirmation() {
        sentConfirmation = nil
    }

    /// A shown confirmation is a success HFR confirmed: it goes by itself; the cross is the other way (#864).
    private func confirmationDidChange() {
        guard sentConfirmation != nil else { return confirmationTimer.cancel() }
        confirmationTimer.arm { [weak self] in self?.clearSentConfirmation() }
    }

    /// Whether the row shows as unread: HFR's state, until the member has seen the conversation's last page; or marked
    /// unread here, until a later load says what HFR holds.
    func isUnread(_ thread: PrivateMessageThread) -> Bool {
        markedUnread[thread.id] != nil || (thread.isUnread && openedThreads[thread.id] == nil)
    }

    /// "Marquer comme non lu" ended in `reader`, a reader of `thread` (LOT-127). HFR's confirmation closes the conversation and reloads
    /// the list, as legacy pops and refetches (`OnlineMessagesTableViewController.m:900-903`): keeping the reader would show a
    /// thread HFR now holds unread, and its next load could read it again. A failure changes nothing on the row.
    func markUnreadEnded(_ thread: PrivateMessageThread, in reader: TopicReaderModel, _ outcome: TopicFlagOutcome) async {
        switch outcome {
        case .failed(let reason), .retryable(let reason):
            // Only the reader that sent it holds the failure: the same conversation opened again has a new one, which shows nothing.
            if readerSlot.model !== reader { actionFailure = reason }
        case .done(let message):
            sentConfirmation = message
            // Legacy adds one for a row that showed read (`MPListView.swift:536-540` @ 87fe0d1c).
            if !isUnread(listed(thread)) { privateMessageCount?.adjust(by: 1) }
            markedUnread[thread.id] = loadCount
            if selected?.id == thread.id { selected = nil }
            // Recorded before the reload, which may fail: the member's own action is not news (LOT-140; #1006: it alone).
            await recordUnread(listed(thread))
            await refresh()
        }
    }

    /// Remembers that the reader shows page `page` of `pageCount` of `thread`, so its row is shown read without a request.
    /// Only the last page counts: earlier pages leave newer messages unseen. A row that names no thread page opens nothing,
    /// so it stays unread. What HFR itself does on a thread page fetch is not captured (spec, pending capture), hence this
    /// is a local display state only; the next load brings HFR's own state back.
    func markOpened(_ thread: PrivateMessageThread, page: Int, of pageCount: Int) {
        guard page >= pageCount, openingTarget(of: thread) != nil else { return }
        // Legacy takes one off the badge for a row that showed unread (`MPListView.swift:497-502` @ 87fe0d1c): once per read.
        let wasUnread = isUnread(listed(thread))
        if wasUnread { privateMessageCount?.adjust(by: -1) }
        openedThreads[thread.id] = loadCount
        markedUnread[thread.id] = nil
        // Whether or not this list showed it unread: the ledger may hold it from a check since (#1006).
        if let topic = thread.summary.topicID?.topic, let ledgerThread { Task { await ledgerThread(topic, nil) } }
    }

    private func load(page: Int, isShown: Bool = true) async {
        requestedPage = page
        loadIsShown = isShown
        loadCount += 1
        let mine = loadCount
        let source = source
        let isLoggedIn = isLoggedIn
        let applied = await loader.load { () async throws(ListLoadError) -> MessageListContent in
            guard await isLoggedIn() else { return .signedOut }
            return MessageListContent(page: try await source.privateMessages(page: page))
        }
        // Only the newest load applied the content on screen; a superseded one returning late must not reset the state.
        guard mine == loadCount else { return }
        if let error = loader.error {
            // HFR refused the session while the cookie is still there: same as an expired one, the reader must not stay open.
            if case .notAuthenticated = error { selected = nil }
            return
        }
        // A load that applied nothing (stopped under the list) leaves on screen a page from before the local marks: they stay,
        // and the ledger is not handed that page again (#1192, as the topic list does).
        guard applied else { return }
        // Threads opened while this load was running were not in its answer: they stay read until the next load. A thread the
        // answer does not list (another page, deleted) stays read too: its reader may still be open on the tap's value, and the
        // badge's -1 / +1 must not take that stale value for the row (#762).
        let answered = Set(loader.value?.threads.map(\.id) ?? [])
        openedThreads = openedThreads.filter { $0.value >= mine || !answered.contains($0.key) }
        markedUnread = markedUnread.filter { $0.value >= mine }
        deletedThreads = deletedThreads.filter { $0.value >= mine }
        // A session that expired while a conversation was open: the list asks for a login, the reader must not keep showing it.
        if loader.value == .signedOut { selected = nil } else if loadIsShown { await recordReadState() }
    }
}
