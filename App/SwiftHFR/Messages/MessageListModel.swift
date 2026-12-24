import Foundation
import HFRModels
import HFRParsing
import HFRStorage
import Observation

// Port of HFRswift/Swift/MPListView.swift (MPListViewModel, :235-431) and Classes/ObjCMPTopicsLoaderWorker.m (:7-17) @ 87fe0d1c.
// Differences: the group test is `PrivateMessageThread.isGroup`; the list reloads at each appearance (GAP-110). Page 1 only and one
// list, as legacy: the pager was removed by #2054, the « Tous / MP / MP multiples » switch by #1937 (parity reset, #1911).
/// State of the private message list (LOT-126): page 1 of the member's conversations, the one chosen opened in the reader.
///
/// Same loading rules as the topic lists (one load at a time, rows kept while reloading or after a failure). Logged out, nothing is
/// requested: the list says a login is needed.
@MainActor
@Observable
final class MessageListModel {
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

    /// The list became visible: first load, or a refresh, because reading a conversation elsewhere changes its unread state.
    /// Rows stay meanwhile.
    func onAppear() async {
        loadIsShown = true
        guard !loader.isLoading else { return }
        await load()
    }

    /// Loads the list in the background when nothing was loaded (`LaunchPrefetch`; legacy `ensureLoaded`, `MPListView.swift:307-311`
    /// @ 87fe0d1c). The member sees none of it, so nothing is recorded as seen, unless the list appears meanwhile.
    func prefetch() async {
        guard loader.value == nil, !loader.isLoading else { return }
        await load(isShown: false)
    }

    /// Reloads the list.
    func refresh() async { await load() }

    /// Asks again for a load stopped while the window was away (`SceneAwareList`).
    func retry() async { await load() }

    /// A tap on the notification of a new MP: the list, reloaded, no conversation open (`MainWindow.swift:1656-1665` @ 87fe0d1c).
    func showList() async {
        selected = nil
        await load()
    }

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

    /// Whether the row shows as unread: HFR's state, until the member has seen the conversation's last page; or marked
    /// unread here, until a later load says what HFR holds.
    func isUnread(_ thread: PrivateMessageThread) -> Bool {
        markedUnread[thread.id] != nil || (thread.isUnread && openedThreads[thread.id] == nil)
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

    /// Page 1, the only one legacy's list has (`Classes/ObjCMPTopicsLoaderWorker.m:7-17` @ 87fe0d1c).
    private func load(isShown: Bool = true) async {
        loadIsShown = isShown
        loadCount += 1
        let mine = loadCount
        let source = source
        let isLoggedIn = isLoggedIn
        let applied = await loader.load { () async throws(ListLoadError) -> MessageListContent in
            guard await isLoggedIn() else { return .signedOut }
            return MessageListContent(page: try await source.privateMessages(page: 1))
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
        // answer does not list (pushed off page 1, deleted) stays read too: its reader may still be open on the tap's value, and the
        // badge's -1 / +1 must not take that stale value for the row (#762).
        let answered = Set(loader.value?.threads.map(\.id) ?? [])
        openedThreads = openedThreads.filter { $0.value >= mine || !answered.contains($0.key) }
        markedUnread = markedUnread.filter { $0.value >= mine }
        deletedThreads = deletedThreads.filter { $0.value >= mine }
        // A session that expired while a conversation was open: the list asks for a login, the reader must not keep showing it.
        if loader.value == .signedOut { selected = nil } else if loadIsShown { await recordReadState() }
    }
}
