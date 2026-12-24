import Foundation
import HFRModels
import HFRNetwork
import HFRParsing
import HFRStorage
import Observation

// One class holds the reader's state (below); its loading rules (#108, #566) stay next to the state they guard.
// swiftlint:disable file_length

// Port of HFRswift/Swift/MessagesView.swift (MessagesView.loadPage, WebView.ScrollRequest) @ 2440d79. Differences: when HFR serves
// another page than the one asked (past the end, R24), the shown target takes the served page number (LOT-167);
// the flag message is followed by the legacy separator (LOT-111, GAP-063, UXD-11).
/// State of the topic reader (LOT-083): one page at a time, page navigation, refresh, links.
///
/// Loading rules (LOTS "Issues to open" #6 and #7, issues #107 and #108): one load at a time, a newer load or `cancel()`
/// supersedes the older one, whose result is dropped; the page on screen stays while a load runs and after it fails; a
/// refresh reloads the page on screen. The page the user opens is fetched with the session exactly once (E25); nothing
/// is prefetched, but a refresh at the end of the last page asks for the page after it once, as legacy (`probeNextPage`, #1700).
@MainActor
@Observable
// The reader's state is one class (LOT-083); LOT-086 adds the quote request to it. Splitting it is a refactor of its own.
// swiftlint:disable:next type_body_length
final class TopicReaderModel {
    /// The page shown, nil before the first successful load.
    private(set) var page: ReaderPage?
    /// A load is running.
    private(set) var isLoading = false
    /// Failure of the latest load; cleared by the next success.
    private(set) var error: ListLoadError?
    /// The document for the web view; replaced by every successful load.
    private(set) var document: ReaderDocument?
    /// The token of the last document the web view reported as ready (DOMContentLoaded and images routed).
    private(set) var readyToken: Int?
    /// The token of the last document whose pictures all loaded or failed (`reader.js`'s `loaded`): ends the title's spinner (#2030).
    private var loadedToken: Int?
    /// Latest in-page scroll request.
    private(set) var scrollRequest: ScrollRequest?
    /// The reader a followed link opened, shown above this one; going back clears it and finds this page as it was left
    /// (LOT-137, legacy pushes a reader per link: `MessagesView.swift:3896-3927` at `21173e77`).
    private(set) var linkedReader: TopicReaderModel?
    /// Legacy's toast after a confirmed write (`showSuccessToast`, `MessagesView.swift:5162-5176` @ 87fe0d1c, #2032): « Hooray » for
    /// a reply or an edit, HFR's sentence for a delete; set only by a confirmed write (LOT-084, LOT-088).
    private(set) var replyConfirmation: String? {
        didSet { confirmationDidChange() }
    }

    /// Clears that toast by itself after legacy's 1.6 s (#864, #2032).
    let confirmationTimer = ConfirmationAutoDismiss()
    /// The message menu on screen; nil when none.
    var presentedMenu: MessageMenu?
    /// « Connectez-vous pour bloquer » was picked in the author menu (LOT-159 D3), or « Se connecter » in the search entry's
    /// sign-in alert (#821, #1951): the reader opens the login.
    var asksLogin = false
    /// The toast of the last menu action (the lists' sentences), through `showMenuFeedback`.
    var menuFeedbackState = MenuFeedbackState()
    /// Clears that confirmation by itself, and never under VoiceOver (#1541).
    let menuFeedbackTimer = ConfirmationAutoDismiss()
    /// Where "Marquer comme non lu" stands (LOT-127).
    var markUnreadState = MarkUnreadState.idle
    /// The reply the reader asks its screen to open: set by "Répondre" and by a quote, taken by `takePendingReply()` (LOT-086).
    var pendingReply: ReplyRequest?
    /// A composer is being prepared (a quote being fetched, or an edit form, #1190): another waits for it, as legacy's
    /// `isLoadingQuoteTemplate` (LOT-086).
    var isLoadingQuote = false {
        didSet {
            if isLoadingQuote { writeOutcome = nil } else { composerLoading = nil }
        }
    }
    /// What the notice over the page says while a quote or a reply form loads; nil shows none. It lives as long as `isLoadingQuote` at
    /// most, so a failure, a cancel or a dropped quote never leaves it on screen (#2051).
    var composerLoading: ComposerLoading?
    /// The quote or reply prefill that failed, with what to run again: the screen's alert (#1722).
    var quoteFailure: QuoteFailure?
    /// The messages of this topic selected for a multi-quote, as last read from the session (the menu reads it again before it opens).
    var quoteSelected: Set<Int> = []
    /// The in-topic search whose match this reader shows (#1703); nil in a reader no search opened.
    var searchCriteria: TopicSearchCriteria?
    /// Title until the page gives its own.
    let initialTitle: String
    /// Where the topic's draft came from as far as this reader knows, which labels it when a quote takes its place (legacy
    /// `activeComposerDraftSource`, `MessagesView.swift:3168` @ 87fe0d1c, #2032).
    @ObservationIgnored var replyDraftSource = ArchivedDraftSource.quickReply
    /// The composers open over this reader (#653): while one is, the page still scrolls but its taps and actions do nothing.
    private(set) var openComposers: Set<ReaderComposer> = []
    /// Whether a composer or a write whose state lives outside this model is under way, asked by `holdsColumn` (#2031).
    @ObservationIgnored var composerProbes: [ReaderWriteProbe: @MainActor () -> Bool] = [:]
    /// The sheets open over this reader, apart from its composers (`cover(_:isOpen:)`, #2031).
    var covers: Set<ReaderCover> = []
    /// Actions of a message menu under way: their answer is told on this reader (#2031).
    var actionsUnderWay = 0
    /// How the latest write ended; nil once another one starts (#2031).
    var writeOutcome: ReaderWriteOutcome?

    /// The page last asked for (shown, or failed): what "Réessayer" asks again.
    private(set) var requested: ReaderTarget
    /// Where the page last asked for opens, kept so "Réessayer" after a failed latest-post load still opens at the end.
    private var requestedAnchor: AnchorRule
    /// The filter mode (#2031): the reader stands for a filter's batches, for as long as it lives. Nil in every other reader.
    let postFilter: ReaderPostFilter?
    /// The page on screen is the batch of `postFilter`, not a page of the topic (one picked in the « … » menu).
    private(set) var showsFilteredBatch = false
    /// The page last asked for is that batch: what « Réessayer » shows again.
    private var requestedBatch = false
    /// The target of the page on screen (topic and page as served), what a refresh reloads.
    private(set) var shown: ReaderTarget?
    /// The reload a confirmed or unconfirmed write asked for and that has not delivered yet (#908): a disappearance that stops
    /// it (`viewDidDisappear`) leaves it owed, and the screen coming back or the last composer closing runs it, so the result
    /// of a send is never lost to a page that stays as it was before the write. Any newer load that delivers settles it.
    private(set) var owedFollowUp: WriteFollowUp?
    /// The owed reload started when the last composer closed (tests await it).
    @ObservationIgnored private(set) var owedTask: Task<Void, Never>?

    /// Places the legacy reply draft the import left for this topic when a page of it is delivered (LOT-158); nil when logged
    /// out or in a preview.
    @ObservationIgnored var legacyDrafts: LegacyDraftResolver?
    /// The last placement started by a delivered page (tests await it).
    @ObservationIgnored private(set) var legacyDraftTask: Task<Void, Never>?

    /// The poll sheet's model, kept here (not in a view) so it outlives the view: a vote in flight or possibly counted is
    /// never offered again from a fresh form when the topic is reopened (LOT-136).
    private var heldPoll: PollModel?

    private let source: any TopicPageSource
    var registry = MessageActionRegistry()
    /// The multi-quote selection and the quote engine of the current account; nil when logged out (LOT-086).
    @ObservationIgnored var quoting: (any QuoteOpening)?
    let renderOptions: @Sendable () -> ReaderRenderOptions
    /// The options the document on screen was built with, to spot a setting that changed since.
    private var appliedOptions: ReaderRenderOptions?
    /// The flag message the document draws a line after (legacy separator, LOT-111).
    private var separatorAfter: Int?
    private var generation = 0
    /// The reader view instance that appeared last (`ReaderViewerID`): only its disappearance stops a load. Two views can
    /// share this model (a replacement view appears before the old one disappears), and the old one must not stop the load
    /// the new one waits for (issue #566).
    private var viewer: Int?
    /// The document `documentDidFail` reported: its error ends when that same document reports ready, never another one's.
    private var failedToken: Int?
    private var nextToken = 0
    private var nextScrollID = 0
    private var task: Task<Void, Never>?
    /// The last probe for a new page (`probeNextPage`, tests await it).
    @ObservationIgnored private(set) var probeTask: Task<Void, Never>?
    /// The viewer on screen when the web view reported `readyToken`: another view has its own web view, which has not shown
    /// that document yet (issue #750).
    private var readyViewer: Int?

    /// The longest a page is waited for before « Le chargement du topic a expiré. » and "Réessayer": legacy's 10 s, from the start of
    /// the load to the page's answer (`beginTopicLoad` / `completeTopicLoad`, `MessagesView.swift:3668-3704` @ 87fe0d1c, #2030). The
    /// web view's own time is not in it, as legacy, which bounds it apart (`ReaderWebController.revealLimit`).
    nonisolated static let waitLimit = Duration.seconds(10)
    /// How the wait is timed; tests replace it with a clock they drive.
    @ObservationIgnored var waitClock: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    @ObservationIgnored private var waitWatch: Task<Void, Never>?
    /// The current wait ended on `waitLimit`: the screen coming back loads again, as it does after a stopped load, and a
    /// retry clears the timeout as it starts.
    private var waitExpired = false
    /// A reader view shows this reader (`onAppear(viewer:)` until that viewer's `viewDidDisappear`): only then is a wait
    /// watched, so a wait left off screen never comes back as a stale timeout (Fable, #786).
    private var isOnScreen = false

    /// How many readers a followed link stacked below this one: 0 for a reader opened from a list, the opener's plus one for a
    /// reader a link pushed (legacy `navigationDepth`, `MessagesView.swift:4021, 4720` @ 87fe0d1c; #682). The title shows it from 1.
    let depth: Int

    /// A reader that will open `target`; nothing is fetched before `onAppear()`. With `opensAtLastMessage` the first load
    /// (and "Réessayer" after its failure) opens at the page's last message like a reply does, for a link that stands for
    /// "the latest message" (legacy `#bas`) rather than for a message of its own. With `postFilter` it opens on the filter's batch,
    /// without a request.
    init(
        target: ReaderTarget,
        title: String = "",
        source: any TopicPageSource,
        opensAtLastMessage: Bool = false,
        depth: Int = 0,
        renderOptions: @escaping @Sendable () -> ReaderRenderOptions = { ReaderRenderOptions() },
        postFilter: ReaderPostFilter? = nil
    ) {
        self.postFilter = postFilter
        self.depth = max(depth, 0)
        self.requested = target
        self.requestedAnchor = opensAtLastMessage ? .lastMessage : .target
        self.initialTitle = title
        self.source = source
        self.renderOptions = renderOptions
    }

    /// Navigation title, with the "TU" abbreviation legacy applies to the reader title (`TopicTitle`).
    var title: String {
        if let title = page?.title, !title.isEmpty { return TopicTitle.displayed(title) }
        return TopicTitle.displayed(initialTitle)
    }

    /// The web view has shown a document at least once (the first page appears at DOMContentLoaded, not blank before).
    var hasShownDocument: Bool { readyToken != nil }

    /// The spinner beside the title (legacy `isWebContentLoading`, `MessagesView.swift:3496-3512` @ 87fe0d1c, #2030): from the start of
    /// a load until the page and its pictures are there, or the load failed.
    var isContentLoading: Bool {
        isLoading || (error == nil && document != nil && loadedToken != document?.token)
    }

    /// First appearance: loads the target once. A view that appears again (rotation, column change) loads nothing, unless
    /// nothing is shown, loading or failed (a load stopped when a view went away): then it loads again. A write's reload that
    /// a disappearance stopped (`owedFollowUp`, #908) runs again too, unless a composer is open. `viewer` names the view that
    /// appears, which becomes the one whose disappearance may stop a load (`viewDidDisappear`).
    func onAppear(viewer: Int? = nil) async {
        // A `.task` whose view already went away (a quick tab flick) must not take the load over from the view still there.
        guard !Task.isCancelled else { return }
        if let viewer {
            isOnScreen = true
            self.viewer = viewer
            // A new view (the same topic opened again) has a new web view: the document is not shown until it says so (#750).
            if readyToken != nil, let shownBy = readyViewer, shownBy != viewer {
                readyToken = nil
                loadedToken = nil
            }
        }
        ReaderLog.debug(
            "appear model=\(debugID) viewer=\(viewer ?? -1) page=\(page != nil) loading=\(isLoading) error=\(error != nil)"
        )
        if let owedFollowUp, page != nil, !isLoading, !suspendsPageInteractions {
            await runOwed(owedFollowUp)
            return
        }
        guard page == nil, !isLoading, error == nil || waitExpired else {
            watchWait()
            return
        }
        await openFirst() // which starts the watch
    }

    /// The first page: the target, or the filter's batch.
    private func openFirst() async {
        guard postFilter != nil else {
            await load(requested, keepsScrollPosition: false, anchor: requestedAnchor)
            return
        }
        await showFilteredBatch()
    }

    /// Shows the batch of `postFilter` at its top, as a page the reader had just read.
    func showFilteredBatch() async {
        guard let result = postFilter?.result else { return }
        await load(ReaderTarget(source: .topic(result.topic), page: result.endPage), keepsScrollPosition: false, batch: result.page)
    }

    /// A reader view went away: stops the load in flight only when that view is the last one that appeared, so a view
    /// replaced by another one on the same model never stops the new view's load (issue #566).
    func viewDidDisappear(viewer: Int) {
        let current = self.viewer == viewer
        ReaderLog.debug("disappear model=\(debugID) viewer=\(viewer) current=\(current) loading=\(isLoading)")
        guard current else { return }
        self.viewer = nil
        isOnScreen = false
        cancel() // its `watchWait()` ends the watch: the wait belongs to the screen that left
    }

    /// A number for the debug trace that tells models apart; never shown.
    private var debugID: Int { ObjectIdentifier(self).hashValue & 0xFFFF }

    /// Reloads the page on screen (not page 1, not the page first opened); the content stays while it runs and after a
    /// failure. Before anything is shown, retries the first load. `atPageEnd`: the end of the page was on screen; on the last page
    /// the refresh then also looks for a page HFR opened meanwhile (`probeNextPage`, #1700), without waiting for it.
    func refresh(atPageEnd: Bool = false) async {
        guard !suspendsPageInteractions else { return }
        guard let shown else {
            await openFirst()
            return
        }
        let before = page
        let delivered = await load(shown.atPage(shown.page), keepsScrollPosition: true)
        guard delivered, error == nil, let before else { return }
        probeNextPage(after: before, atPageEnd: atPageEnd)
    }

    /// Asks once for the page after the last one when `TopicPageRefreshProbePolicy` says so: `before` is the page as it was before
    /// the refresh that just delivered. Only the page count follows (the › arrow, « N / M »): the page shown, its document and its
    /// place stay, and a failure is silent. A newer load cancels it, as legacy's fetch does (`cancelTopicPageFetch`). It is the
    /// request the member's › would send, with the session: the page it finds is read for HFR, as with legacy's probe.
    private func probeNextPage(after before: ReaderPage, atPageEnd: Bool) {
        // The quote view (#1039) has no pager: another page of it cannot be asked for.
        guard let shown, let page, case .topic = shown.source else { return }
        let policy = TopicPageRefreshProbePolicy(
            previousPage: before.currentPage, previousMaxPage: before.maxPage,
            loadedPage: page.currentPage, loadedMaxPage: page.maxPage,
            // Legacy opens at the bottom, which the policy asks for, only a page that had a message (`MessagesView.swift:5080-5090`).
            atPageEnd: atPageEnd && !before.messages.isEmpty
        )
        guard let number = policy.nextPageToProbe else { return }
        let source = self.source
        let target = shown.atPage(number)
        probeTask = Task { [weak self] in
            guard let answer = try? await source.page(for: target), !Task.isCancelled else { return }
            self?.probeDidAnswer(answer, askedFrom: shown)
        }
    }

    /// The probe's answer, dropped when a load runs or the page on screen is no longer the one it was asked from.
    private func probeDidAnswer(_ answer: ReaderPage, askedFrom asked: ReaderTarget) {
        guard !isLoading, shown == asked, let page else { return }
        let maxPage = TopicPageRefreshProbePolicy.mergedMaxPage(
            currentMaxPage: page.maxPage, probeCurrentPage: answer.currentPage, probeMaxPage: answer.pagerMaxPage
        )
        guard maxPage > page.maxPage else { return }
        self.page?.maxPage = maxPage
    }

    /// Asks again for the page that failed.
    func retry() async {
        guard !suspendsPageInteractions else { return }
        if requestedBatch {
            await showFilteredBatch()
        } else {
            await load(requested, keepsScrollPosition: requestedAnchor == .position, anchor: requestedAnchor)
        }
    }

    /// Opens page `number` of the topic (clamped to the known pages), at its top or, `atLastMessage`, at its last message
    /// (legacy ‹ and "Dernier post", `MessagesView.swift:4168-4178, 4234-4236` @ 2440d79).
    func goToPage(_ number: Int, atLastMessage: Bool = false) async {
        guard !suspendsPageInteractions, let shown, let page else { return }
        let clamped = min(max(1, number), page.maxPage)
        // The batch counts as the last page it read: legacy scrolls for the page it is on (`navigateToPage`, `MessagesView.swift:4951-4954`
        // @ 87fe0d1c).
        if showsFilteredBatch, clamped == page.currentPage {
            let edge = atLastMessage ? page.messages.last : page.messages.first
            if let document, let edge { scroll(to: edge.numreponse, in: document) }
            return
        }
        await load(shown.atPage(clamped), keepsScrollPosition: false, anchor: atLastMessage ? .lastMessage : .target)
    }

    /// Rebuilds the page on screen when a display setting (layout, signatures) changed since it was built, without a
    /// request: the typed page is kept, so only the document changes and the scroll position stays. A no-op when nothing
    /// changed or nothing is shown, so it is cheap to call on every settings notification.
    func applyDisplaySettings() {
        guard let page, let appliedOptions, !isLoading else { return }
        let options = currentRenderOptions()
        guard options != appliedOptions else { return }
        self.appliedOptions = options
        nextToken += 1
        // Not a load: a page whose spinner ended keeps none.
        if loadedToken == document?.token { loadedToken = nextToken }
        document = ReaderDocument(
            token: nextToken,
            html: TopicHTMLBuilder.document(for: page, token: nextToken, options: options, separatorAfter: separatorAfter),
            anchor: nil,
            keepsScrollPosition: true
        )
    }

    /// `applyDisplaySettings()` as a hook that holds this model weakly, for a sheet that outlives the tap that opened it.
    var displaySettingsHook: @MainActor () -> Void { { [weak self] in self?.applyDisplaySettings() } }

    /// Follows a page swipe (legacy `DragGesture`): the next page opens at its top, the previous one at its last message.
    func swipe(_ swipe: PageSwipe) async {
        // Not while the web view still shows the previous document: the page on screen would be the wrong starting point. Never in the
        // filter mode, as legacy (`MessagesView.swift:5401` @ 87fe0d1c).
        guard postFilter == nil, !suspendsPageInteractions, let shown, let page, !isLoading, readyToken == document?.token else { return }
        switch swipe {
        case .next where page.currentPage < page.maxPage:
            await load(shown.atPage(page.currentPage + 1), keepsScrollPosition: false)
        case .previous where page.currentPage > 1:
            await load(shown.atPage(page.currentPage - 1), keepsScrollPosition: false, anchor: .lastMessage)
        default: break
        }
    }

    /// Whether a previous page exists.
    var canGoToPrevious: Bool { (page?.currentPage ?? 1) > 1 }
    /// Whether a next page exists.
    var canGoToNext: Bool { page.map { $0.currentPage < $0.maxPage } ?? false }

    /// Follows a forum link: a post of the page shown is scrolled to without a request; anything else opens in a new reader
    /// above this one (`linkedReader`), so going back returns to this page at the position it was left.
    func follow(_ target: ReaderTarget) {
        // A second tap while the pushed reader is on its way: the first link wins.
        guard !suspendsPageInteractions, linkedReader == nil else { return }
        // A message link names no page (issue #106): it is on screen when the page shown holds that message. A filter's batch is no page
        // of the topic: « Voir dans le sujet non filtré » always opens above it.
        if !showsFilteredBatch, let shown, let page, let anchor = target.anchor, target.source == shown.source,
           target.numreponse != nil || target.page == page.currentPage,
           let document, page.messages.contains(where: { !$0.isContinuation && $0.numreponse == anchor }) {
            scroll(to: anchor, in: document)
            return
        }
        linkedReader = TopicReaderModel(
            target: target, title: target.source == shown?.source ? title : "", source: source, depth: depth + 1,
            renderOptions: renderOptions
        )
    }

    private func scroll(to post: Int, in document: ReaderDocument) {
        nextScrollID += 1
        scrollRequest = ScrollRequest(id: nextScrollID, token: document.token, anchor: post)
    }

    /// Whether this reader shows a private conversation (`cat=prive`).
    var isPrivateConversation: Bool {
        switch requested.source {
        case .topic(let topic): topic.category == .privateMessages
        case .quotingMessages(let link): link.topic.category == .privateMessages
        }
    }

    /// The reader opened by a link was closed (back).
    func closeLinkedReader() {
        linkedReader = nil
    }

    /// Closes every reader links opened above this one. A detail column that replaces this reader calls it first: the column
    /// keeps its stack and only replaces the root (`ReaderColumnStack`), so the new reader would open under the old pushed one
    /// (#512, `SidebarDetailHostedTests`).
    func closeLinkedReaders() {
        var covered: TopicReaderModel? = self
        while let shown = covered {
            covered = shown.linkedReader
            shown.closeLinkedReader()
        }
    }

    /// What the reply composer needs from the page on screen; nil when the page offers no answer form (logged out, locked
    /// topic: `#repondre_form` is absent, LOT-033), names no topic (the draft is kept per topic), or its answer link names
    /// another topic.
    var replyTarget: ReplyTarget? {
        // Same origin rule as `PostingFlow`: a link it would refuse (another port) offers no reply.
        guard let page, let formURL = page.answerURL, formURL.port == nil || formURL.port == 443,
              let topic = page.topicID else { return nil }
        // `#repondre_form` comes after the messages (`R61d`): a link that names another topic would post there under this
        // topic's draft, so a parser slip offers no reply instead. Its link carries `cat` and `post`, or, on a topic with no
        // sub-category, is the rewritten `/hfr/<forum>/repondre-<post>-<page>.htm` matched to the page's own URL (#1658).
        guard HFRURL.answerLink(formURL.absoluteString, names: topic, servedAt: page.pageURL?.absoluteString) else { return nil }
        return ReplyTarget(formURL: formURL, topic: topic)
    }

    /// A composer over this reader opened or closed (#653): its presenter reports it, from the sheet's own state.
    /// The last one closing runs a write's reload that waited for it (#908) while the reader is on screen.
    func composer(_ composer: ReaderComposer, isOpen: Bool) {
        if isOpen, !openComposers.contains(composer) { writeOutcome = nil }
        if isOpen { openComposers.insert(composer) } else { openComposers.remove(composer) }
        // Legacy's label of the draft on disk after an edit or an MP (`MessagesView.swift:4311, 4351` @ 87fe0d1c); a reply sets its own.
        switch composer {
        case .edit where isOpen: replyDraftSource = .archived
        case .privateMessage where isOpen: replyDraftSource = .quickReply
        case .reply, .edit, .privateMessage: break
        }
        guard !isOpen, let owedFollowUp, canRunOwed else { return }
        owedTask = Task { [weak self] in await self?.runOwedIfStillDue(owedFollowUp) }
    }

    /// The reader can run an owed reload now: on screen, a page shown, nothing loading, no composer open.
    private var canRunOwed: Bool { openComposers.isEmpty && isOnScreen && page != nil && !isLoading }

    /// The task the last composer closing queued runs after what that turn started, such as the reload of the reply just
    /// sent (#950 round 3): it runs `followUp` only while it is still what is owed and the reader can still run it, so a
    /// stale edit reload never cancels a newer one.
    private func runOwedIfStillDue(_ followUp: WriteFollowUp) async {
        guard owedFollowUp == followUp, canRunOwed else { return }
        await runOwed(followUp)
    }

    /// The reply composer closed: after a confirmed reply, legacy's « Hooray » and `reloadAfterReply`. Any other close changes
    /// nothing.
    /// A filter's batch follows the same rule: it stays unless it ends the topic.
    func composerDidClose(_ reason: ReplyComposerModel.CloseReason, nearPageEnd: Bool = false) async {
        guard case .sent = reason else { return }
        showConfirmation(ReplyComposerModel.sentToast)
        await reloadAfterReply(nearPageEnd: nearPageEnd)
    }

    /// The model of the page's poll for the sheet; nil when the page has none or a composer is open over it (#653). The held
    /// model is reused for this account while it holds a vote (sending, counted or possibly counted); otherwise a fresh one
    /// starts from the page's poll.
    func pollModel(voter: (any PollVoting)?, account: String?) -> PollModel? {
        guard offersPoll, let poll = page?.poll else { return nil }
        if let held = heldPoll, held.account == account, held.holdsVote {
            held.pageDidReload(poll)
            return held
        }
        let fresh = PollModel(poll: poll, voter: voter, account: account, reload: { [weak self] in await self?.refresh() })
        // The member checks the topic, as after an unconfirmed reply (#2031).
        fresh.onUnconfirmed = { [weak self] in self?.writeOutcome = .toCheck }
        heldPoll = fresh
        return fresh
    }

    /// An action of a message menu is under way.
    var isPerformingAction: Bool { actionsUnderWay > 0 }

    /// A vote is on its way.
    var isVoting: Bool { heldPoll?.isBusy ?? false }

    /// Hides the reply confirmation.
    func clearReplyConfirmation() {
        replyConfirmation = nil
    }

    /// A shown confirmation is a success HFR confirmed (errors never reach it): it goes by itself; a tap is the other way.
    private func confirmationDidChange() {
        guard replyConfirmation != nil else { return confirmationTimer.cancel() }
        confirmationTimer.arm(delay: ResultToastState.delay) { [weak self] in self?.clearReplyConfirmation() }
    }

    /// Shows the toast of a confirmed write.
    func showConfirmation(_ sentence: String) {
        clearMenuFeedback(serial: menuFeedbackSerial)
        replyConfirmation = sentence
    }

    /// Reloads the page on screen after an edit or a delete: at message `post` (the first one after it when it went) without
    /// the separator a followed anchor draws, or where the user was when `post` is nil. HFR's own refresh names the form's
    /// `page`, this very page (`W31`, `W32`), and past the end it redirects to the last page (`R24`).
    func reloadPage(at post: Int?) async {
        guard let shown else { return }
        await load(
            shown.atPage(shown.page), keepsScrollPosition: post == nil, anchor: post.map(AnchorRule.message) ?? .target,
            followUp: .page(message: post)
        )
    }

    /// After a confirmed reply, as legacy's `reloadAfterPostedReply` (`MessagesView.swift:5120-5149` @ 87fe0d1c, #2032), in a topic
    /// and in a private conversation alike: a page before the last one does not move; the last one is loaded again, once. From
    /// near its end the reader lands on the message that was the last, the new ones below it, or on the end of the page when nothing
    /// newer is on it (HFR opened a page for the reply);
    /// from higher up it stays where it is. Legacy's line of the new messages follows the former last message in both cases. Near
    /// the end, a page HFR opened for the reply only lengthens the pager (`maybeProbeNextPageAfterRefresh`, `:3735-3773`).
    func reloadAfterReply(nearPageEnd: Bool) async {
        guard let before = page, let shown, before.currentPage >= before.maxPage else { return }
        let last = before.messages.last { !$0.isContinuation }?.numreponse
        let atEnd = nearPageEnd && last != nil
        var target = shown.atPage(shown.page)
        target.anchor = last
        let delivered = await load(
            target, keepsScrollPosition: !atEnd, anchor: atEnd ? .afterReply : .position, followUp: .reply(nearPageEnd: nearPageEnd)
        )
        guard delivered, error == nil else { return }
        probeNextPage(after: before, atPageEnd: atEnd)
    }

    /// Runs the reload a write still owes (#908): the screen came back, or the last composer closed, after a disappearance
    /// stopped it.
    private func runOwed(_ followUp: WriteFollowUp) async {
        ReaderLog.debug("owed follow-up model=\(debugID)")
        switch followUp {
        case .page(let post): await reloadPage(at: post)
        case .reply(let nearPageEnd): await reloadAfterReply(nearPageEnd: nearPageEnd)
        }
    }

    /// Stops the load in flight; the content stays.
    func cancel() {
        let interrupted = task != nil
        if interrupted { ReaderLog.debug("load cancelled model=\(debugID) generation=\(generation)") }
        task?.cancel()
        task = nil
        generation += 1
        isLoading = false
        if interrupted { applyDisplaySettings() } // a setting changed during the load that never delivered
        watchWait()
    }

    /// The web view reports a document as ready; an older document's report is ignored.
    func documentDidBecomeReady(token: Int) {
        guard token == document?.token else { return }
        readyToken = token
        readyViewer = viewer
        // The same document shown after all (loaded again when its screen came back): its own failure is over.
        if failedToken == token {
            failedToken = nil
            error = nil
        }
        watchWait()
    }

    /// The web view reports the pictures of a document as loaded or failed; an older document's report is ignored.
    func documentDidLoad(token: Int) {
        if token == document?.token { loadedToken = token }
    }

    /// The web view could not show the document `token` (its navigation failed twice): the screen offers a retry instead of
    /// waiting (issue #566). An older document's report is ignored. The controller reports only a navigation of its own that
    /// never became ready, so an earlier ready of the same token (another view's web view) does not hide this failure.
    func documentDidFail(token: Int) {
        guard token == document?.token else { return }
        ReaderLog.debug("document failed model=\(debugID) token=\(token)")
        failedToken = token
        readyToken = nil
        error = .other
        watchWait()
    }

    /// Bounds the wait for a page (issue #750): one watch per wait on screen, from the start of a load until the page is read, the
    /// load fails or the screen leaves; on `waitLimit` the wait turns into `timedOut` with "Réessayer". A load stopped while its
    /// screen stays, with no page to show, keeps its watch: legacy's timer runs on too.
    private func watchWait() {
        guard isWaiting, isOnScreen else {
            waitWatch?.cancel()
            waitWatch = nil
            return
        }
        guard waitWatch == nil else { return }
        let clock = waitClock
        waitWatch = Task { [weak self] in
            do { try await clock(Self.waitLimit) } catch { return }
            guard !Task.isCancelled else { return } // a wait that ended meanwhile; a newer one has its own watch
            self?.waitDidExpire()
        }
    }

    /// A page is asked for, or none was ever read and nothing says why.
    private var isWaiting: Bool { isLoading || (page == nil && error == nil) }

    private func waitDidExpire() {
        waitWatch = nil
        guard isWaiting, isOnScreen else { return }
        ReaderLog.debug("wait expired model=\(debugID) loading=\(isLoading) document=\(document?.token ?? -1)")
        waitExpired = true
        error = .timedOut
        if task != nil { cancel() } // after `error`: the watch must not start again
    }

    // MARK: - Loading

    /// The reload a write asks for once its composer closed (#908).
    enum WriteFollowUp: Equatable {
        /// The page on screen, at this message (an edit) or where the user was (a delete).
        case page(message: Int?)
        /// The last page, from near its end or not (a reply).
        case reply(nearPageEnd: Bool)
    }

    /// Where a loaded document opens.
    private enum AnchorRule: Equatable {
        /// At the target's own anchor, when the page holds it.
        case target
        /// At the target's anchor, the former last message, when a newer one follows it, else at the end of the page (a reply sent near
        /// the end; legacy `resolvedRestoration`, `MessagesView.swift:3713-3733` @ 87fe0d1c).
        case afterReply
        /// Where the reader was; the target's anchor only places the line of the new messages (after a reply).
        case position
        /// At the page's last message.
        case lastMessage
        /// At this message, or the first one after it (after an edit).
        case message(Int)
    }

    /// Returns whether this load delivered its result (false when a newer load or `cancel()` superseded it). `followUp` is
    /// what this load owes a write (#908); once it delivers, it settles what is owed. `batch` is the filter's page to show, already read:
    /// nothing is requested.
    @discardableResult
    private func load(
        _ target: ReaderTarget, keepsScrollPosition: Bool, anchor rule: AnchorRule = .target, followUp: WriteFollowUp? = nil,
        batch: ReaderPage? = nil
    ) async -> Bool {
        task?.cancel()
        probeTask?.cancel()
        generation += 1
        let mine = generation
        if let followUp { owedFollowUp = followUp }
        requested = target
        requestedAnchor = rule
        requestedBatch = batch != nil
        isLoading = true
        failedToken = nil // this load owns `error` now: an old document's ready must not clear its failure
        if waitExpired {
            // "Réessayer" after a timeout: the screen waits again, under a new watch, instead of keeping the error up.
            waitExpired = false
            error = nil
        }
        // Each load gets the whole limit: the watch of a wait that started earlier must not cut a load that just started.
        waitWatch?.cancel()
        waitWatch = nil
        watchWait()
        ReaderLog.debug("load start model=\(debugID) generation=\(mine) page=\(target.page)")
        let source: any TopicPageSource = if let batch { ReadyTopicPage(page: batch) } else { self.source }
        // The document is built in the load, off the main actor (#1498). Nothing else bumps `nextToken` while this load runs
        // (`applyDisplaySettings()` waits for `isLoading`, a superseded load never delivers), so this is the token `finish` takes.
        let build = DocumentBuild(
            token: nextToken + 1, options: currentRenderOptions(),
            separatorAfter: [.target, .afterReply, .position].contains(rule) ? target.anchor : nil
        )
        let task = Task { [weak self] in
            let result = await TopicReaderModel.fetch(target, from: source, building: build)
            // Delivered, page or failure: what a write owed is settled, in the same turn (a failure shows "Réessayer").
            self?.settleFollowUp(generation: mine)
            self?.finish(result, target: target, keepsScrollPosition: keepsScrollPosition, anchor: rule, generation: mine)
        }
        self.task = task
        await task.value
        return generation == mine
    }

    /// What the document of a loaded page is built with.
    private struct DocumentBuild: Sendable {
        var token: Int
        var options: ReaderRenderOptions
        var separatorAfter: Int?
    }

    /// A loaded page and its document, built where it was parsed.
    private struct LoadedPage: Sendable {
        var page: ReaderPage
        var build: DocumentBuild
        var html: String
    }

    nonisolated private static func fetch(
        _ target: ReaderTarget, from source: any TopicPageSource, building build: DocumentBuild
    ) async -> Result<LoadedPage, ListLoadError> {
        do throws(ListLoadError) {
            // A cancellation nobody asked for (`cancel()` and a newer load cancel this task): asked once more (#566, #1191).
            let page = try await retryingUnrequestedCancellation(cancelledAs: .cancelled) {
                () async throws(ListLoadError) -> ReaderPage in try await source.page(for: target)
            }
            // Superseded or cancelled: `finish` drops the page, so the document is not built.
            if Task.isCancelled { return .failure(.cancelled) }
            let html = TopicHTMLBuilder.document(
                for: page, token: build.token, options: build.options, separatorAfter: build.separatorAfter
            )
            return .success(LoadedPage(page: page, build: build, html: html))
        } catch {
            return .failure(error)
        }
    }

    /// Load `mine` delivers: what a write owed is settled, unless a newer load or `cancel()` superseded it.
    private func settleFollowUp(generation mine: Int) {
        if mine == generation { owedFollowUp = nil }
    }

    /// Where `loaded` opens: at a message, at its end, or neither.
    private static func landing(_ rule: AnchorRule, of target: ReaderTarget, on loaded: ReaderPage) -> (anchor: Int?, atEnd: Bool) {
        let messages = loaded.messages.lazy.filter { !$0.isContinuation }
        // A message, or the first one after it when it was deleted (legacy `closePostID`, LOT-111).
        func atOrAfter(_ number: Int?) -> Int? {
            number.flatMap { number in messages.first { $0.numreponse >= number }?.numreponse }
        }
        switch rule {
        case .target: return (atOrAfter(target.anchor), false)
        case .afterReply:
            let hasNewer = messages.contains { $0.numreponse > (target.anchor ?? 0) }
            return hasNewer ? (atOrAfter(target.anchor), false) : (nil, true)
        case .position: return (nil, false)
        case .lastMessage: return (loaded.messages.last { !$0.isContinuation }?.numreponse, false)
        // The edited message is the one repeated at the top of the page: the page opens there (#2052).
        case .message(let post) where loaded.messages.contains(where: { $0.isContinuation && $0.numreponse == post }): return (nil, false)
        case .message(let post): return (atOrAfter(post), false)
        }
    }

    private func finish(
        _ result: Result<LoadedPage, ListLoadError>, target: ReaderTarget, keepsScrollPosition: Bool, anchor rule: AnchorRule,
        generation mine: Int
    ) {
        ReaderLog.debug(
            "load finish model=\(debugID) generation=\(mine) current=\(mine == generation) success=\(result.isSuccess)"
        )
        // A superseded or cancelled load never delivers (issue #108).
        guard mine == generation else { return }
        isLoading = false
        task = nil
        switch result {
        case .success(let delivery):
            let loaded = delivery.page
            // The quote view stays the quote view (#1039): the page's topic would make a refresh ask for the whole topic.
            let source: ReaderTarget.Source = if case .quotingMessages = target.source {
                target.source
            } else {
                loaded.topicID.map(ReaderTarget.Source.topic) ?? target.source
            }
            // HFR may serve another page than the one asked (past the end): the target follows the page served.
            // Its served URL comes along: the next page of the topic is asked for at its canonical path (#1394).
            shown = ReaderTarget(source: source, page: loaded.currentPage, servedPage: loaded.pageURL)
            page = loaded
            showsFilteredBatch = requestedBatch
            heldPoll?.pageDidReload(loaded.poll)
            // The topic is open: a draft legacy kept for its number becomes its reply draft (LOT-067 D1).
            if let legacyDrafts, let topic = loaded.topicID { legacyDraftTask = Task { await legacyDrafts.resolve(topic) } }
            error = nil
            nextToken += 1
            presentedMenu = nil
            let landing = Self.landing(rule, of: target, on: loaded)
            appliedOptions = delivery.build.options
            separatorAfter = delivery.build.separatorAfter
            // The invariant above makes this the document built in the load; were it ever broken, build here rather than
            // show a document numbered for another token.
            let html = delivery.build.token == nextToken ? delivery.html : TopicHTMLBuilder.document(
                for: loaded, token: nextToken, options: delivery.build.options, separatorAfter: delivery.build.separatorAfter
            )
            document = ReaderDocument(
                token: nextToken,
                html: html,
                anchor: landing.anchor,
                keepsScrollPosition: keepsScrollPosition && landing.anchor == nil,
                opensAtEnd: landing.atEnd
            )
        case .failure(let failure):
            // A cancellation that reaches here was not asked for and came twice: an error, never a screen left waiting with
            // no page, no load and no error (issue #566).
            error = failure == .cancelled ? .other : failure
        }
        applyDisplaySettings() // a setting changed while this load ran and did not deliver a page
        watchWait()
    }
}

private extension Result {
    var isSuccess: Bool {
        if case .success = self { return true }
        return false
    }
}
