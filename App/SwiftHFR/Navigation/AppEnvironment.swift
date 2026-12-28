import Foundation
import HFRNetwork
import HFRStorage

/// Composition of the engine objects the screens share, built for one session: the current account's, or the logged-out
/// one. Rebuilt whenever `AccountsModel.currentSessionGeneration` changes (LOT-081), so no screen keeps a previous
/// account's session or lists.
struct AppEnvironment {
    let session: HFRSession
    let dataSource: any ForumDataSource
    /// The one place the Apple category rule and the review account name live (Q-7); the AQ feed reuses it.
    let visibility: ForumVisibility
    /// The current account's key (`md_user` value, `AccountsModel.current?.id`), nil when logged out.
    let currentAccountName: String?
    /// Topic pages for the reader (LOT-083), fetched with this session.
    let topicPages: any TopicPageSource
    /// Image client and settings of the reader.
    let reader: ReaderServices
    /// The private message list (LOT-126), fetched with this session.
    let privateMessages: any PrivateMessageSource
    /// Reply composer of the current account (LOT-084); nil when logged out.
    let composer: ComposerServices?
    /// The post filter (LOT-114): cookie-less page reads and the criteria from the settings.
    let filteredPosts: FilteredPostsServices
    /// Folded favourites sections and super-favourites of the current account (LOT-124).
    let favoriteStores: FavoritesStores
    /// Flag writes of the current account (LOT-125): list rows and the message menu; nil when logged out.
    let flagActions: TopicFlagActions?
    /// The writes of the Messages rows' menus (#676); nil when logged out.
    var threadActions: MessageThreadActions? {
        flagActions.map { MessageThreadActions(flags: $0, deleter: LiveMessageThreadDeleter(session: session)) }
    }
    /// Avatars of the MP rows' correspondents the cache lacks (#714): id lookup without cookies, profile with the session (#1363);
    /// nil when logged out.
    let memberAvatars: MemberAvatarPrefetcher?
    /// The reader's copy of the pseudo lists (LOT-117), refreshed after the MPStorage sync changes the blocklist (LOT-131).
    let pseudoListsSnapshot: PseudoListsSnapshot
    /// The current account's blocklist changes for its MPStorage sync (LOT-131); nil when logged out.
    let blocklistChanges: BlocklistChangeLog?
    /// The unread private messages count behind the Messages badge: shared by every window of the app (LOT-146).
    /// Nil in a root built alone, which then counts for itself.
    let privateMessageCount: PrivateMessageCount?
    /// Where the Plus tab's AQ list and badge come from (LOT-133); nil in an environment built by hand (tests), so no root
    /// fetches the live feed with the address of the Info.plist. `make` sets the live one.
    var qualityAlertsSource: (any QualityAlertsSource)?
    /// The AQ feed already read that the roots of this environment count from (#1398): the app's (`QualityAlertsLaunchFeed.shared`)
    /// from `make`; nil in an environment built by hand (tests), whose roots each get their own, so no test leaves a feed to another.
    var qualityAlertsFeed: QualityAlertsLaunchFeed?
    #if DEBUG
    /// Capture mode (#1826): the signed-in state is simulated, with no cookie; `isLoggedIn` answers true.
    var simulatesLogin = false
    #endif

    /// The account an environment is built for: its key (`md_user`, URL-encoded) and the pseudo the member sees.
    private struct AccountNames {
        let key: String?
        let displayName: String?
    }

    /// The environment for `session`. `displayName` is the account's pseudo as displayed, what an AQ report carries; the key when nil, as
    /// legacy (`currentAccountIdentity`, `Common.swift:1338-1351` @ 87fe0d1c).
    static func make(
        session: HFRSession, accountName: String?, displayName: String? = nil, avatarRefresh: AvatarRefresh? = nil,
        privateMessageCount: PrivateMessageCount? = nil
    ) -> AppEnvironment {
        #if DEBUG
        let isCapture = CaptureMode.isActive
        #else
        let isCapture = false
        #endif
        return build(
            session: session, account: AccountNames(key: accountName, displayName: displayName ?? accountName),
            avatarRefresh: avatarRefresh, count: privateMessageCount, isCapture: isCapture
        )
    }

    /// The forum search of this environment: none in the capture mode, which sends no request (#1826).
    var searchSource: any ForumSearchSource {
        #if DEBUG
        if simulatesLogin { return UnavailableForumSearch() }
        #endif
        return LiveForumSearchSource(session: session)
    }

    #if DEBUG
    /// The environment of the capture mode (#1826), whatever the launch arguments: tests build it to check what it wires.
    static func makeCapture(session: HFRSession, accountName: String?) -> AppEnvironment {
        build(
            session: session, account: AccountNames(key: accountName, displayName: accountName), avatarRefresh: nil, count: nil,
            isCapture: true
        )
    }
    #endif

    private static func build(
        session: HFRSession, account: AccountNames, avatarRefresh: AvatarRefresh?, count privateMessageCount: PrivateMessageCount?,
        isCapture: Bool
    ) -> AppEnvironment {
        let accountName = account.key
        let transports = Transports(session: session, isCapture: isCapture)
        let fetcher = transports.fetcher
        let source = LiveForumDataSource(fetcher: fetcher, transport: transports.pages)
        let lists = PseudoListsSnapshot(store: PseudoListsSnapshot.liveStore, account: accountName)
        // One held list per account for every window (LOT-146), one stream per window.
        let blocklistChanges = accountName.map { BlocklistChangeLog(held: .shared(for: $0)) }
        // Every page read hands its authors' avatars to the cache (GAP-230); each write refreshes the MP rows.
        let avatars = transports.isCapture ? transports.avatarStore(refresh: avatarRefresh) : AvatarStore.live(refresh: avatarRefresh)
        let pages = AvatarFillingTopicPageSource(
            base: RefreshingTopicPageSource(
                base: LiveTopicPageSource(fetcher: fetcher, session: transports.pages, normalizer: LiveContentNormalizer()), lists: lists
            ),
            store: avatars
        )
        let flagActions = accountName == nil || transports.isCapture ? nil : TopicFlagActions(writer: LiveTopicFlagWriter(session: session))
        let reader = readerServices(
            transports: transports, account: account, lists: lists, flagActions: flagActions, blocklistChanges: blocklistChanges
        )
        return AppEnvironment(
            session: session, dataSource: source, visibility: ForumVisibility(), currentAccountName: accountName,
            topicPages: pages, reader: reader,
            privateMessages: LivePrivateMessageSource(fetcher: fetcher),
            composer: transports.composer(account: accountName),
            // The same lists as the reader's, refreshed at the start of each run (a run can start from a topic list, with no reader
            // load before it).
            filteredPosts: .live(
                store: UserDefaultsSettingsStore(), pseudo: accountName, allowlist: { lists.current.allowlistWithoutBlocked },
                prepare: { await lists.refresh() }
            ),
            favoriteStores: .live(account: accountName),
            flagActions: flagActions,
            // Only the MP list asks, and it needs an account; the id lookup never carries the session, the profile does (#1363).
            memberAvatars: accountName == nil || transports.isCapture ? nil : .live(fetcher: fetcher, session: session, store: avatars),
            pseudoListsSnapshot: lists, blocklistChanges: blocklistChanges,
            privateMessageCount: privateMessageCount,
            qualityAlertsSource: transports.isCapture ? nil : LiveQualityAlertsSource.configured(from: Bundle.main.infoDictionary ?? [:]),
            qualityAlertsFeed: .shared
        ).capturing(transports.isCapture)
    }

    /// The reader's services (LOT-083), built for one session; its images go through `transports.images`.
    private static func readerServices(
        transports: Transports, account: AccountNames, lists: PseudoListsSnapshot,
        flagActions: TopicFlagActions?, blocklistChanges: BlocklistChangeLog?
    ) -> ReaderServices {
        let accountName = account.key
        let session = transports.session
        var reader = ReaderServices(
            imageFetcher: ReaderImageFetcher(transport: transports.images),
            settings: .live(
                store: UserDefaultsSettingsStore(), pseudo: accountName,
                pseudoLists: { lists.current }
            ),
            // HFR serves profiles to a logged-in session only (#1363, `R1363a`); without a login no request leaves.
            profiles: LiveUserProfileSource(session: session),
            flagActions: flagActions,
            pseudoLists: PseudoListManager(
                store: PseudoListsSnapshot.liveStore, account: accountName, snapshot: lists, blocklistChanges: blocklistChanges
            ),
            moderatorAlerts: accountName == nil || transports.isCapture ? nil : LiveModeratorAlerter(session: session),
            moderatorAlertMail: ModeratorAlertMail.address(from: Bundle.main.infoDictionary ?? [:])
        )
        // The composer's own store (one actor per file), so a profile and the picker show the same favourites.
        if let accountName, !transports.isCapture {
            reader.smileyFavorites = SmileyFavoritesAccess(store: ComposerServices.liveSmileyFavorites, account: accountName)
        }
        // The displayed pseudo, never the key: the AQ service stores and shows what it is sent (#1302).
        reader.qualityAlerts = transports.isCapture ? nil : LiveQualityAlertsSource.services(
            from: Bundle.main.infoDictionary ?? [:], pseudo: account.displayName
        )
        return reader
    }

    /// This environment in the capture mode (#1826): the signed-in state is simulated. Itself in a Release build.
    private func capturing(_ isCapture: Bool) -> AppEnvironment {
        #if DEBUG
        var copy = self
        copy.simulatesLogin = isCapture
        return copy
        #else
        return self
        #endif
    }

    /// Where the page reads and the reader's images go: the forum in production; in the capture mode (#1826, Debug builds only) the
    /// in-memory `CaptureTransport`, which refuses every host, so no request leaves the device.
    private struct Transports {
        let session: HFRSession
        let fetcher: PageFetcher
        /// The transport of the reads `PageFetcher` has no endpoint for.
        let pages: any HTTPTransport
        let images: any HTTPTransport
        let isCapture: Bool

        init(session: HFRSession, isCapture: Bool) {
            #if DEBUG
            if isCapture {
                let capture = CaptureTransport()
                self.init(
                    session: session, fetcher: PageFetcher(session: capture, anonymous: capture), pages: capture, images: capture,
                    isCapture: true
                )
                return
            }
            #endif
            self.init(
                session: session, fetcher: PageFetcher(session: session), pages: session, images: ReaderImageFetcher.sharedTransport,
                isCapture: false
            )
        }

        /// The composer of the current account: in the capture mode (#1878) one that opens but sends nothing, uploads nothing and
        /// downloads no smiley list; nil when logged out.
        func composer(account: String?) -> ComposerServices? {
            #if DEBUG
            if isCapture { return account.map { ComposerServices.capture(account: $0) } }
            #endif
            return .live(session: session, account: account)
        }

        /// The avatar cache of a capture: it never downloads.
        func avatarStore(refresh: AvatarRefresh?) -> AvatarStore {
            #if DEBUG
            return .live(refresh: refresh, loader: NoAvatars())
            #else
            return .live(refresh: refresh)
            #endif
        }

        private init(session: HFRSession, fetcher: PageFetcher, pages: any HTTPTransport, images: any HTTPTransport, isCapture: Bool) {
            self.session = session
            self.fetcher = fetcher
            self.pages = pages
            self.images = images
            self.isCapture = isCapture
        }
    }

    /// The environment of the current account, or of the logged-out session when there is none.
    @MainActor
    static func current(
        of accounts: AccountsModel, avatarRefresh: AvatarRefresh? = nil, privateMessageCount: PrivateMessageCount? = nil
    ) -> AppEnvironment {
        make(
            session: accounts.forumSession, accountName: accounts.current?.id, displayName: accounts.current?.displayName,
            avatarRefresh: avatarRefresh, privateMessageCount: privateMessageCount
        )
    }

    /// Pseudo of the current account for the Q-7 rule, nil when logged out. Read from the account list, not from the
    /// jar, so the rule and the account menu always agree.
    var accountName: @Sendable () async -> String? {
        { [currentAccountName] in currentAccountName }
    }

    /// Whether the session holds a usable login cookie (an expired current account reads as logged out).
    var isLoggedIn: @Sendable () async -> Bool {
        #if DEBUG
        if simulatesLogin { return { true } }
        #endif
        return { [session] in await session.isLoggedIn() }
    }
}
