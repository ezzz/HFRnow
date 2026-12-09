import HFRModels
import SwiftUI
import WebKit

// The screen wires every handler of the reader here, and the sheet of a tapped smiley (#1682) is one more; the rest is in extensions.
// swiftlint:disable file_length

// Port of HFRswift/Swift/MessagesView.swift (MessagesView: bottom page toolbar, Safari view, composer sheet) @ 2440d79, and its
// end-of-page bar and edit-menu callout @ 87fe0d1c (`ReaderPageControls`, `ReaderMessageEditMenu`). Differences: an "Actualiser" at the
// end, an optional "N / M" bubble (#1690), a pull past the end refreshes (#820); the page runs under the glass bars; videos on tap
// (GAP-058, 060; UXD-10). The tab bar is hidden while a topic is open, as legacy does (`.toolbar(.hidden, for: .tabBar)`,
// Favorites.swift:807, MessagesView.swift:3256; GAP-008, UXD-02), but only in compact width (the split collapsed, also on a Pro Max in
// landscape, #431) and only when the reader's tab is the selected one: list and reader side by side (iPad, a foldable's inner screen) keep
// the bar, the only way to switch tabs there. The full-screen Plus search and offline readers keep it in regular width too (see GAP-008).
/// The detail column: one topic page in a web view, page navigation, refresh, links, video players on tap and the composers
/// (`ReaderComposerPresenter`). A followed forum link pushes another reader (legacy `MessagesView.openInternalTopic`); its
/// host wraps it in a `NavigationStack` (`ReaderColumn`, `MessageReaderColumn`).
struct TopicReaderView: View {
    let model: TopicReaderModel
    let services: ReaderServices
    /// The current account's composer; nil when logged out.
    var composer: ComposerServices?
    /// Starts the post filter on this topic (LOT-114); nil hides the menu entry.
    var onFilterPosts: (() -> Void)?
    /// A filter run is reading pages: the menu entry is disabled meanwhile.
    var filterIsBusy = false
    /// Told how "Marquer comme non lu" ended (LOT-127): the conversation's list; nil when no list hosts this reader.
    var onMarkUnread: MarkUnreadHost?
    /// The members of a group MP, owner first (`GroupParticipants.names(of:)`, #901); empty elsewhere, which hides the entry.
    var participants: [String] = []
    /// The post filter of the readers outside Catégories and Favoris (#1554); a host's own `onFilterPosts` wins.
    @Environment(\.readerFiltering) private var readerFiltering
    @State private var controller: ReaderWebController?
    /// This view instance, for the model: another view on the same model must not stop this one's load (issue #566).
    @State private var viewerID = ReaderViewerID.next()
    /// The offline save of this topic (LOT-139); nil without offline services (the offline reader, previews).
    @State private var saver: OfflineSaveModel?
    @State private var search: TopicSearchModel?
    /// The sign-in prompt of the search entry while logged out (#821), and the accounts screen it leads to.
    @State private var askingSignIn = false
    @State private var showsAccounts = false
    @State private var external: ExternalLink?
    @State private var video: VideoItem?
    @State private var pictureLink: PendingPictureLink?
    @State private var smileySheet: ReaderSmileyItem?
    /// The open image viewer (LOT-109); a fresh model per tap.
    @State private var viewer: ImageViewerModel?
    /// The profile sheet, the author menu's MP composer and their handlers (issues #595, #652).
    @State private var authorMenu = AuthorMenuFlow()
    @State private var askingPage = false
    @State private var showsParticipants = false
    /// The page's end is on screen (`reader.js`): the end-of-page bar (#820).
    @State private var atPageEnd = false
    /// The swipe and reply button settings, and the display settings, followed while the reader is on screen (#750).
    @State private var settings = ReaderSettingsWatch()
    /// "Editer" and "Supprimer" of the message menu (LOT-088); nil until the menu is installed, and logged out.
    @State private var writes: MessageWriteModel?
    /// "Alerter" of the message menu (LOT-135); nil until the menu is installed.
    @State private var alerts: ModeratorAlertModel?
    /// « Bookmark » of the message menu (LOT-132); nil until the menu is installed.
    @State private var bookmarks: BookmarkActionModel?
    /// « AQ » of the message menu (LOT-134); nil until installed, and without an account or an AQ address.
    @State private var qualityAlerts: QualityAlertActionModel?
    /// The session's MPStorage sync, where bookmarks live (LOT-132); nil logged out.
    @Environment(MPStorageSyncModel.self) private var mpStorage: MPStorageSyncModel?
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.isSelectedRootTab) private var isSelectedTab
    @Environment(\.rootHasTabBar) private var rootHasTabBar
    @Environment(\.barsInSideColumn) private var barsInSideColumn
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(ExperimentalSettings.self) private var experimental: ExperimentalSettings?

    var body: some View {
        ZStack {
            if let controller {
                // The page runs under the bars and banners (HIG Layout: extend content under the bars, LOT-186); what they cover
                // is the safe area this full-height reader ignores, handed to the web view.
                ReaderUnderBars { obscured in
                    ReaderWebView(
                        controller: controller, document: model.document, scrollRequest: model.scrollRequest,
                        obscured: obscured
                    )
                }
                .opacity(model.hasShownDocument ? 1 : 0)
                .accessibilityHidden(!model.hasShownDocument)
                .simultaneousGesture(pageSwipe, including: settings.swipesPages ? .all : .none)
            }
            ReaderStateOverlay(model: model, retry: retry, refresh: refresh)
        }
        // The side column of the bars takes the page's background, not the screen's darker one (#1808).
        .modifier(ReaderSideColumnBackground())
        .navigationTitle(model.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(ReaderTabBar.visibility(sizeClass: sizeClass, isSelectedTab: isSelectedTab), for: .tabBar)
        .safeAreaInset(edge: .top) {
            if let error = model.error, model.page != nil, model.hasShownDocument {
                // "Réessayer" does nothing under an open composer (#653): dimmed, as "Actualiser".
                LoadFailureBanner(error: error, retry: retry).disabled(model.suspendsPageInteractions)
            }
        }
        // Inside the composers: above a docked bar, never over it (#853).
        .overlay(alignment: .bottom) { ReaderMenuFeedbackBanner(model: model) }
        .modifier(ReaderReplyFlow(model: model, composer: composer))
        .modifier(ReaderEditFlow(writes: writes))
        .modifier(ReaderAuthorMenuSheet(flow: authorMenu, model: model))
        .modifier(ReaderComposerGuard(model: model, controller: controller, isEditing: writes?.editor != nil))
        .modifier(ReaderAlertFlow(alerts: alerts))
        .modifier(ReaderBookmarkFlow(bookmarks: bookmarks))
        .modifier(ReaderQualityAlertFlow(alerts: qualityAlerts))
        .modifier(ReaderSearchFlow(model: model, composer: composer, search: $search))
        .modifier(ReaderPollFlow(model: model, composer: composer))
        .modifier(ReaderMarkUnreadFlow(model: model, actions: services.flagActions, host: onMarkUnread))
        .offlineSave(model: model, saver: saver)
        .toolbar {
            // `depth` is constant for a reader's life: a depth 0 reader keeps the system title, the bar's items never change identity.
            if model.depth > 0 { ReaderDepthTitleToolbar(depth: model.depth, title: model.title) }
            ReaderPageControls(buttons: pageButtons)
            ToolbarItem(placement: .primaryAction) { ReaderRefreshButton(model: model, refresh: refresh) }
            overflowToolbar
        }
        // Always attached (empty under the system bottom bar), so the page's identity never changes with the placement (#565).
        .safeAreaBar(edge: .bottom) { ReaderPageStrip(buttons: pageButtons) }
        .alert("Connexion requise", isPresented: $askingSignIn) {
            Button("Annuler", role: .cancel) {}
            Button("Se connecter") { showsAccounts = true }
        } message: {
            Text("Connecte-toi pour rechercher dans un sujet.")
        }
        .sheet(isPresented: $showsAccounts) { AccountsView() }
        .signInToBlockSheet(isPresented: Bindable(model).asksLogin)
        .sheet(isPresented: $showsParticipants) { GroupParticipantsSheet(pseudos: participants) }
        .modifier(ReaderPageSheetFlow(model: model, isPresented: $askingPage))
        .onChange(of: model.presentedMenu) { _, menu in controller?.showMessageMenu(menu, of: model) }
        .onChange(of: model.document?.token) { atPageEnd = false }
        .readerSmileySheet($smileySheet, composer: composer)
        .modifier(ReaderPictureLinkPrompt(pending: $pictureLink, open: { act in controller?.openConfirmed(act) { open($0) } ?? open(act) }))
        .webLinkOpener($external)
        .sheet(item: $video) { item in VideoPlayerSheet(embed: item.embed) }
        .fullScreenCover(item: $viewer) { ImageViewerView(model: $0) }
        .sheet(item: $authorMenu.profile, onDismiss: { [model, authorMenu] in
            model.applyDisplaySettings()
            authorMenu.profileDidClose() // the MP composer or the toast a quick action asked for (#652)
        }, content: { UserProfileView(model: $0, services: services) })
        .navigationDestination(item: LinkedReader.binding(of: model)) { linked in
            // A private conversation too: it answers through its own page, as when opened from Messages (LOT-128, #1189).
            TopicReaderView(model: linked.model, services: services, composer: composer)
        }
        .appScreenBackground().onAppear(perform: makeController)
        // A view that comes back hands the document again: its load may have been stopped before it was ready (issue #566).
        .onAppear {
            controller?.viewAppeared()
            controller?.show(model.document)
        }
        .onAppear {
            if saver == nil { saver = ReaderOfflineSave.saver(services.offline) } // DISABLED(offline, #822): nil, see there
        }
        // The selection menu offers its quotes once the page has an answer form (and not at all logged out).
        .onChange(of: model.canQuote) { controller?.offersSelectionQuote = model.offersSelectionQuote }
        .modifier(ReaderAnnouncements(model: model))
        // The settings screen writes `UserDefaults`: a display setting changed there reaches the open reader at once.
        .onAppear { settings.start(services.settings, changed: model.displaySettingsHook) }
        .task {
            installMenuActions()
            await model.onAppear(viewer: viewerID)
        }
        .onDisappear {
            // Covered by the reader of a followed link: this page stays as it is, for the way back.
            // Same for the image viewer (a full-screen cover calls it): stopping would turn the pending pictures into links.
            guard model.linkedReader == nil, viewer == nil else { return }
            // The controller checks the window first (issue #750), and calls `leave()` back through `events.left`.
            if let controller { controller.viewDisappeared() } else { leave() }
        }
    }

    /// « Filtrer les posts »: the host's own start, else the root's filter on the page shown (#1554); nil hides the entry.
    private var filterAction: (() -> Void)? {
        ReaderFilterEntry.action(
            explicit: onFilterPosts, fallback: services.isSavedCopy ? nil : readerFiltering, page: model.page,
            isPrivateConversation: model.isPrivateConversation
        )
    }

    /// The "…" overflow, in legacy's order (#645): see `ReaderOverflowToolbar`. None under an open composer (#653).
    @ToolbarContentBuilder
    private var overflowToolbar: some ToolbarContent {
        let page = model.page
        let pages = page.map { $0.maxPage > 1 } ?? false
        let offered = !model.suspendsPageInteractions
        let reply = model.overflowReply(behavior: settings.replyButton, hasComposer: composer != nil)
        ReaderOverflowToolbar(
            entries: ReaderOverflow.entries(
                search: ReaderSearchFlow.isOffered(model: model, composer: composer, services: services),
                reply: reply.offered,
                participants: !participants.isEmpty, // from the list row, so offered while the page loads too
                offline: ReaderOfflineSave.isOffered(model: model, saver: saver),
                filter: filterAction != nil && offered,
                pages: pages && offered),
            search: {
                switch ReaderSearchFlow.tap(topic: model.page?.topicID, searcher: composer?.topicSearcher) {
                case .search(let topic, let searcher): search = TopicSearchModel(topic: topic, searcher: searcher)
                case .signIn: askingSignIn = true
                case nil: break
                }
            },
            reply: reply,
            offline: AnyView(Group { if let saver, let page { ReaderOfflineMenuItems(saver: saver, model: model, page: page) } }),
            filter: { filterAction?() },
            filterIsBusy: ReaderFilterEntry.isBusy(explicit: onFilterPosts, explicitBusy: filterIsBusy, fallback: readerFiltering),
            pages: AnyView(Group {
                if let page { ReaderPageMenuItems(model: model, maxPage: page.maxPage, askPage: { askingPage = true }) }
            }),
            participants: { showsParticipants = true })
    }

    /// The legacy horizontal drag that changes the page, when the setting is on (read at the end of each drag).
    private var pageSwipe: some Gesture {
        DragGesture().onEnded { value in
            guard services.settings.swipesPages(), let page = model.page,
                  let swipe = PageSwipe.of(
                      translation: value.translation, predictedEnd: value.predictedEndTranslation,
                      page: page.currentPage, maxPage: page.maxPage,
                      startedInHorizontalScroller: controller?.touchStartedInScroller ?? false
                  )
            else { return }
            Task { await model.swipe(swipe) }
        }
    }

    /// The reply button, nil when there is none (logged out, `reply_button_behavior` hidden, no page yet); greyed « Sujet
    /// fermé » on a page of messages served logged in without an answer form (#1650).
    private var replyButton: ReaderReplyButton? {
        guard let page = model.page else { return nil }
        let shown = ReaderReplyButton.Page(
            servedLoggedIn: page.servedLoggedIn, hasMessages: !page.messages.isEmpty, hasAnswerForm: page.answerURL != nil,
            hasReplyTarget: model.replyTarget != nil)
        return ReaderReplyButton.of(behavior: settings.replyButton, loggedIn: composer != nil, page: shown)
    }

    /// Does what a tapped link means (LOT-137).
    private var defaultBrowser: Bool { services.settings.opensLinksInDefaultBrowser() }

    private func open(_ action: ReaderLinkAction, asking: Bool = false) {
        if asking, let pending = PendingPictureLink(action) { return pictureLink = pending }
        switch action {
        case .reader(let target): model.follow(target)
        // The hook holds the model weakly: the sheet outlives this tap (`UserProfileModel.onListsChanged`).
        case .profile(let id): authorMenu.show(services.profileModel(memberID: id, listsChanged: model.displaySettingsHook))
        case .web(let link): link.open(in: $external, openURL: openURL)
        }
    }

    private func makeController() {
        guard controller == nil else { return }
        let controller = ReaderWebController(
            imageFetcher: services.imageFetcher, autoLoadsThirdPartyImages: services.settings.autoLoadsThirdPartyImages
        )
        controller.events = ReaderWebController.Events(
            ready: { [model] token in model.documentDidBecomeReady(token: token) },
            failed: { [model] token in model.documentDidFail(token: token) },
            link: { [model] url in open(model.action(forLink: url, defaultBrowser: defaultBrowser)) },
            video: { [model] post, index, token in
                if let embed = model.video(post: post, index: index, token: token) { video = VideoItem(embed: embed) }
            },
            position: { [model] post, token in Task { await model.recordPosition(post: post, token: token) } },
            menu: { [model] post, source, anchor, token in
                Task { await model.openMenu(post: post, source: source, anchor: anchor, token: token) }
            },
            quote: { [model] post, text, bold, token in
                Task { await model.quoteSelection(post: post, text: text, bold: bold, token: token) }
            },
            image: { images, index, _ in
                // The controller already checked the document token (a stale page's tap never gets here).
                viewer = ImageViewerModel(images: images, index: index, services: .live(fetcher: services.imageFetcher))
            },
            // A picture inside a link to a page (#912): a forum link opens as any other, the rest asks first.
            pictureLink: { [model] url in open(model.action(forLink: url, defaultBrowser: defaultBrowser), asking: true) },
            smiley: { tapped, _ in smileySheet = ReaderSmileyItem(smiley: tapped) },
            notice: { [model] in model.showMenuFeedback($0) },
            // Weak and through bindings, not `self`: the controller stores this closure, and `self`'s `@State` holds the
            // controller (LOT-087).
            left: { [weak controller, model, viewerID, covered = $viewer, saver = $saver, settings] in
                Self.leave(model: model, viewerID: viewerID, covered: covered.wrappedValue != nil) {
                    saver.wrappedValue?.leave()
                    settings.stop()
                    controller?.stopLoading()
                }
            },
            // On screen again with no `onAppear` (issue #750): the page, its load and the settings come back as `onAppear`
            // brings them.
            returned: { [weak controller, model, viewerID, settings, readerSettings = services.settings] in
                controller?.show(model.document)
                settings.start(readerSettings, changed: model.displaySettingsHook)
                Task { await model.onAppear(viewer: viewerID) }
            }
        )
        ReaderRefresh.wirePageEnd(of: controller, model: model, atPageEnd: $atPageEnd)
        model.adopt(services, composer: composer)
        controller.offersSelectionQuote = model.offersSelectionQuote
        controller.ignoresPageTaps = model.suspendsPageInteractions
        self.controller = controller
    }
}

// Out of the struct body, which reached SwiftLint's `type_body_length` with LOT-135's handler.
extension TopicReaderView {
    /// "Réessayer" and "Actualiser" are tapped on screen: the web view shows what they load even if a lifecycle call stopped it
    /// (#643: "Actualiser does not recover it").
    private func retry() async {
        controller?.resume()
        await model.retry()
    }

    private func refresh() async {
        await ReaderRefresh.run(model: model, controller: controller)
    }

    /// The bottom bar's buttons, for both placements.
    private var pageButtons: ReaderPageButtons {
        ReaderPageButtons(
            model: model, atPageEnd: atPageEnd, voiceOver: voiceOver, askPage: { askingPage = true }, replyButton: replyButton,
            refresh: refresh, placement: bottomPlacement, pageBubble: PageBubbleOption.isOn(experimental) // EXPERIMENTAL(pageBubble, #1690)
        )
    }

    private var bottomPlacement: ReaderBottomBar.Placement {
        ReaderBottomBar.placement(
            rootHasTabBar: rootHasTabBar, tabBar: ReaderTabBar.visibility(sizeClass: sizeClass, isSelectedTab: isSelectedTab),
            sideColumn: barsInSideColumn
        )
    }

    /// The reader left the screen: its load, its offline save and its web view stop.
    private func leave() {
        Self.leave(model: model, viewerID: viewerID, covered: viewer != nil) {
            saver?.leave()
            settings.stop()
            controller?.stopLoading()
        }
    }

    /// `stop` stops the offline save, the settings watch and the web view.
    private static func leave(model: TopicReaderModel, viewerID: Int, covered: Bool, stop: () -> Void) {
        // Checked again here: `events.left` also comes from the web view leaving its window (issue #750).
        guard model.linkedReader == nil, !covered else { return }
        model.viewDidDisappear(viewer: viewerID)
        stop()
    }

    /// The handlers of the merged lots: "Link", the quotes, "Favoris", "Alerter", "Bookmark", "Editer" and "Supprimer". A later lot adds
    /// its handler here, the policy is untouched.
    private func installMenuActions() {
        // Weak: the model stores this registry, a strong capture would keep every reader alive.
        let confirm: @MainActor (String) -> Void = { [weak model] text in
            model?.showMenuFeedback(text) // announced by `ReaderAnnouncements`
        }
        // Weak, declared once out here: a `[weak model]` inside another closure would clash with the outer implicit strong capture.
        let rebuild: @MainActor () -> Void = { [weak model] in model?.applyDisplaySettings() }
        model.quoting = composer?.quoting
        var handlers: [any MessageActionHandler] = [
            LinkActionHandler(copy: { LinkClipboard.copy($0) }, confirm: confirm)
        ]
        handlers += model.quoteHandlers(confirm: confirm)
        // Capture the source, not the view: the view holds the model, which stores this registry (a cycle).
        let services = self.services
        handlers += authorMenu.handlers(
            reader: model, composer: composer, makeProfile: { services.profileModel(memberID: $0, listsChanged: rebuild) },
            confirm: confirm
        )
        if let flagActions = services.flagActions { handlers.append(FavoriteActionHandler(actions: flagActions, confirm: confirm)) }
        handlers += model.pseudoListHandlers(lists: services.pseudoLists, confirm: confirm, rebuild: rebuild)
        let openURL = self.openURL
        // Each appearance installs again: a fresh model with the current services, unless an alert is in progress.
        let alerts = self.alerts.flatMap { $0.isIdle ? nil : $0 } ?? ModeratorAlertModel(
            alerter: services.moderatorAlerts, mailAddress: services.moderatorAlertMail, confirm: confirm,
            openMail: { openURL($0) }
        )
        self.alerts = alerts
        handlers.append(alerts.handler)
        // The saved copy has no account behind it: no bookmark from it.
        let bookmarks = self.bookmarks.flatMap { $0.isIdle ? nil : $0 }
            ?? BookmarkActionModel(mpStorage: services.isSavedCopy ? nil : mpStorage, confirm: confirm)
        self.bookmarks = bookmarks
        handlers.append(bookmarks.handler)
        qualityAlerts = QualityAlertActionModel.reusing(
            qualityAlerts, services: services.isSavedCopy ? nil : services.qualityAlerts,
            page: { [weak model] in model?.page?.title }, confirm: confirm
        )
        if let qualityAlerts { handlers.append(qualityAlerts.handler) }
        if let composer {
            let writes = writes ?? MessageWriteModel(reader: model, services: composer)
            self.writes = writes
            handlers += writes.handlers
        }
        model.install(MessageActionRegistry(handlers))
        controller?.offersSelectionQuote = model.offersSelectionQuote
    }
}
