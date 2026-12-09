import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRStorage
import Observation

// Port of HFRswift/Swift/AQPlusView.swift (AQPlusViewModel, AQBadgeCheckService, AQUnreadCounter) @ 87fe0d1c. Differences: the
// count is recomputed from the feed at each root build instead of read back from `nb_aq` (B23); a request that started before the
// list was shown is dropped by a ticket, not by comparing dates; an item with an unreadable date is not new (LOT-055); the hidden
// category comes from `ForumVisibility` (Q-7); a failed or unreadable answer is a failure state, not an empty list.
/// The Alertes Qualitay list and the "new since" count of the Plus tab: one model per root, shared by the badge and the screen.
///
/// The count is the number of items published at or after the last time the list was shown (`last_check_aq`, default 2010-01-01),
/// after the hidden category is removed, so the badge never counts what the list would not show. Showing the list sets the last
/// check to now and the count to 0; a count request that started before that, or while the list was loading, cannot bring the
/// badge back (no phantom badge).
@MainActor
@Observable
final class QualityAlertsModel {
    /// One row of the list.
    struct Row: Identifiable, Hashable, Sendable {
        /// The feed item.
        let item: AQFeedItem
        /// Published at or after the last time the list was shown (bold row, legacy `isNew`).
        let isNew: Bool
        /// The reader target of the reported message: its page and its anchor are kept (issues #105, #106); nil when the link is
        /// not a topic link of the forum.
        let target: ReaderTarget?

        var id: String { item.id }

        /// What VoiceOver hears besides the text: the state the weight shows (#1160, as topic rows say « Non lu »).
        var accessibilityState: String { isNew ? "Nouvelle" : "" }

        /// The topic title as lists show it (legacy abbreviates "topic unique" and its spellings).
        var title: String { TopicTitle.displayed(item.topicTitle) }
    }

    /// The date before which nothing was ever checked (legacy default `Tue, 1 JAN 2010`, `AQTableViewController.m:303`).
    static let neverChecked = Date(timeIntervalSince1970: 1_262_304_000)

    /// The list's load, with the rules every list shares (#1553): one load at a time, the rows stay while a reload runs or fails,
    /// a load that nobody superseded finishes even when the screen that asked is gone, an unrequested cancellation is retried once.
    let loader = ContentLoader<[Row]>()
    /// The rows of the list, hidden category removed; empty until a load succeeded.
    var rows: [Row] { loader.value ?? [] }
    /// Items newer than the last time the list was shown: the Plus badge.
    private(set) var unreadCount = 0
    /// The list is loading.
    var isLoading: Bool { loader.isLoading }
    /// Why the last load failed; the rows of an earlier success stay on screen.
    var failure: ListLoadError? { loader.error }
    /// A load has ended, in success or failure (the empty state is only true after it).
    var hasLoaded: Bool { loader.value != nil || loader.error != nil }
    /// The build carries no usable AQ address: there is nothing to load and nothing to retry.
    var isUnavailable: Bool { source == nil }

    @ObservationIgnored private let source: (any QualityAlertsSource)?
    @ObservationIgnored private let visibility: ForumVisibility
    @ObservationIgnored private let isLoggedIn: @Sendable () async -> Bool
    @ObservationIgnored private let accountName: @Sendable () async -> String?
    @ObservationIgnored private let store: any SettingsStore
    @ObservationIgnored private let now: @Sendable () -> Date
    /// The feed already read in this process: a rebuilt root counts from it (#1398).
    @ObservationIgnored private let launchFeed: QualityAlertsLaunchFeed
    /// Taken by every request that may change `unreadCount`; only the newest one applies.
    @ObservationIgnored private var countTicket = 0

    /// Creates the model; `source` is nil when the build carries no AQ address.
    init(
        source: (any QualityAlertsSource)?, visibility: ForumVisibility = ForumVisibility(),
        isLoggedIn: @escaping @Sendable () async -> Bool, accountName: @escaping @Sendable () async -> String?,
        store: any SettingsStore, now: @escaping @Sendable () -> Date = { Date() },
        launchFeed: QualityAlertsLaunchFeed = QualityAlertsLaunchFeed()
    ) {
        self.source = source
        self.visibility = visibility
        self.isLoggedIn = isLoggedIn
        self.accountName = accountName
        self.store = store
        self.now = now
        self.launchFeed = launchFeed
    }

    /// The last time the list was shown.
    var lastCheck: Date { store.value(for: SettingKey.aqLastCheck) ?? Self.neverChecked }

    /// The count at launch: waits `delay` (legacy 3 s after the main window, `MainWindow.swift:1178-1192` @ 2440d79), then fetches
    /// the feed, logged out too, and sets the badge. A cancellation during the wait fetches nothing. Legacy reads the feed once per
    /// launch (`MainWindow.swift:1609` @ 87fe0d1c): a root built after a feed was read in this process (an account switch, a
    /// login, a logout, another window) counts from that feed at once, with no wait and no request (#1398).
    func checkAtLaunch(
        after delay: Duration = .seconds(3), sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) async {
        guard let source else { return }
        if launchFeed.items == nil {
            do { try await sleep(delay) } catch { return }
        }
        await count { await launchFeed.feed(fetch: { try? await source.feed() }) }
    }

    /// Fetches the feed and sets the badge, without touching the list or the last check. A failed answer says nothing and keeps the
    /// count (legacy's silent `catch`); an answer that is overtaken by a newer count request or by a load is dropped.
    func refreshCount() async {
        guard let source else { return }
        await count {
            guard let items = try? await source.feed() else { return nil }
            launchFeed.keep(items)
            return items
        }
    }

    /// Sets the badge from the feed `read` gives (nil: nothing learned, the count stays), after the hidden category is removed for
    /// the current viewer; a read overtaken by a newer count request or by a load is dropped. The one count of the launch check
    /// and of `refreshCount`.
    private func count(_ read: () async -> [AQFeedItem]?) async {
        countTicket += 1
        let ticket = countTicket
        let lastCheck = self.lastCheck
        guard let items = await read() else { return }
        let visible = await visibleItems(items)
        guard ticket == countTicket else { return }
        unreadCount = AQClient.newCount(in: visible, since: lastCheck)
    }

    /// Loads the list, then marks it seen: the last check becomes now and the badge 0, after the rows are set (a failure, a stopped
    /// load or one overtaken by a newer load marks nothing).
    func load() async {
        guard let source else { return }
        // A count request already in flight predates this visit: it must not bring the badge back.
        countTicket += 1
        let lastCheck = self.lastCheck
        let applied = await loader.load { [weak self] () async throws(ListLoadError) -> [Row] in
            guard let self else { return [] }
            return try await self.read(source, since: lastCheck)
        }
        guard applied else { return }
        store.set(now(), for: SettingKey.aqLastCheck)
        // A count that started while this load ran read the old last check and may land after it: drop it too.
        countTicket += 1
        unreadCount = 0
    }

    /// Stops the load in flight, keeping the rows (the window went away, #1404); true when there was one.
    func suspendLoad() -> Bool { loader.suspend() }

    /// The rows of the feed as of `lastCheck`: a failure of the service is a failure of the list, never an empty one.
    private func read(_ source: any QualityAlertsSource, since lastCheck: Date) async throws(ListLoadError) -> [Row] {
        let items: [AQFeedItem]
        do throws(AQError) { items = try await source.feed() } catch { throw ListLoadError(error) }
        launchFeed.keep(items)
        return await visibleItems(items).map { Row(item: $0, isNew: AQClient.isNew($0, since: lastCheck), target: Self.target(of: $0)) }
    }

    /// `items` without the hidden category when the viewer is logged out or is the review account (Q-7).
    private func visibleItems(_ items: [AQFeedItem]) async -> [AQFeedItem] {
        guard visibility.hidesCategory(isLoggedIn: await isLoggedIn(), accountName: await accountName()) else { return items }
        return items.filter { Self.category(of: $0.link) != visibility.hiddenCategory }
    }

    /// The `cat` parameter of a reported message's link; the canonical `/hfr/…-sujet_N_P.htm` links carry none.
    static func category(of link: URL) -> CategoryID? {
        URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems?
            .first { $0.name == "cat" }?.value.flatMap(CategoryID.init(queryValue:))
    }

    private static func target(of item: AQFeedItem) -> ReaderTarget? {
        ReaderTarget(link: item.link.absoluteString)
    }
}

extension ListLoadError {
    /// A failed read of the AQ feed. The service's own name stays in the timeout text: it is not the forum (#1553).
    init(_ error: AQError) {
        switch error {
        case .network(.timedOut): self = .serviceTimedOut(service: "Le service des Alertes Qualitay")
        // Not `.server`: its text says « Erreur du forum », and this service is not the forum.
        case .network(.httpStatus): self = .other
        case .network(let network): self = ListLoadError(network)
        case .invalidBaseURL, .invalidTopicID, .http, .redirected, .invalidResponse: self = .other
        }
    }
}

/// One visit of the Alertes Qualitay screen, for `sceneAwareListLoad` (#1404): it asks for the list once per screen, not per
/// appearance (legacy builds a new view model on every push, `PlusTab.swift:38` @ 87fe0d1c, so each visit fetches and marks the
/// list seen, while coming back from a message keeps the screen and its list). The model is shared with the Plus badge.
@MainActor
final class QualityAlertsVisit: SceneAwareList {
    private let model: QualityAlertsModel
    private var hasRequested = false

    init(model: QualityAlertsModel) { self.model = model }

    func onAppear() async {
        guard !hasRequested else { return }
        hasRequested = true
        await model.load()
    }

    func suspendLoad() -> Bool { model.suspendLoad() }
    var hasSuspendedLoad: Bool { model.loader.wasSuspended }
    func retry() async { await model.load() }
}
