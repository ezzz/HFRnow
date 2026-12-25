import Foundation
import UIKit
import WebKit

// The `hfrreader:` scheme handler below shares the controller's private state (download queue, consent, document); a
// file of its own would widen that state's access (#1188 took the file past 400 lines).
// swiftlint:disable file_length

// Port of HFRswift/Swift/MessagesView.swift (WebView, MessageWebView, WebView.Coordinator) @ 2440d79. Differences: no page script,
// strict CSP, everything served by the app's `hfrreader:` scheme, images through policy C and the cookie-less client (GAP-050, 056).
/// Owns the reader's `WKWebView` and enforces what the page may do (LOT-083):
///
/// - nothing remote: the page, its stylesheet and every image come from the app's `hfrreader:` scheme; the Content Security
///   Policy (header and `<meta>`) allows nothing else, and content JavaScript is off;
/// - the only script is `reader.js`, a user script in the app's own content world, which the page cannot reach;
/// - images go through policy C and the cookie-less client (`ReaderImageFetcher`), decided per URL here;
/// - the web view never navigates away: link taps are handed to the app, new windows are refused, and a link's long-press
///   menu is the app's own, without preview;
/// - the data store is non-persistent: no cookie, cache or storage outlives the reader.
@MainActor
final class ReaderWebController: NSObject {
    /// The content world of `reader.js` and of its message channel; the page's own world cannot see either.
    static let world = WKContentWorld.world(name: "SwiftHFRReader")
    /// Name of the message channel (`window.webkit.messageHandlers.reader` in the reader's world).
    static let channel = "reader"
    /// Most images routed per document, so a hostile page cannot make the app hold an unbounded list.
    static let maximumImages = 5_000
    /// Image downloads in flight at once; the others wait their turn.
    static let maximumConcurrentImages = 6

    let webView: QuoteMenuWebView
    /// The message menu, a callout at the tapped "+" (#594).
    let messageMenu = ReaderMessageEditMenu()
    var events = Events()
    /// The last touch started inside a block that scrolls sideways (#672): the page swipe ignores its drag. Reset by the next
    /// touch (legacy) and by a page load, so the first swipe after a page change works.
    private(set) var touchStartedInScroller = false
    private(set) var isSelectingText = false // a text of the page is selected (#534): the page swipe ignores every drag, as legacy
    var ignoresPageTaps = false // a composer is open over the page (#653): it scrolls, its taps (`isTapAction`) do nothing
    /// What the link menu does outside the web view (`ReaderWebController+LinkMenu`); tests replace it.
    var linkMenuEnvironment = ReaderLinkMenu.Environment.live
    /// The in-app text size: applied to the shown document at once (no reload) and to every next one from its start (LOT-169).
    var textScale = TextScale.standard {
        didSet {
            guard textScale != oldValue else { return }
            installUserScripts()
            applyTextScale()
        }
    }

    /// The theme colours (LOT-121): applied like `textScale`, live and from each next document's start.
    var theme = ThemeAppearance.standard {
        didSet {
            guard theme != oldValue else { return }
            applyUnderPageBackground()
            installUserScripts()
            applyTheme()
        }
    }

    /// What the bars and banners cover of the web view, which runs under them (LOT-186; `ReaderWebController+Scroll`).
    var obscuredInsets = UIEdgeInsets.zero {
        didSet { if obscuredInsets != oldValue { applyObscuredInsets(from: oldValue) } }
    }

    let imageFetcher: ReaderImageFetcher
    let autoLoadsThirdPartyImages: @Sendable () -> Bool
    /// The document shown, or loading; nil before the first and after a load stopped before it was ready.
    private(set) var document: ReaderDocument?
    /// The token of the shown document once it reported ready; until then `stopLoading()` forgets the document (issue #566).
    private var readyToken: Int?
    /// The main-frame navigation of the shown document while it may still report ready; nil once stopped or failed.
    private var pageNavigation: WKNavigation?
    /// The shown document's navigation failed once and was started again; a second failure is reported (issue #566).
    private var reloadedAfterFailure = false
    /// `stopLoading()` ran and the screen has not come back (`resume()`): `show` loads nothing, so a re-render of the hidden
    /// view cannot restart the load just stopped (issue #566).
    var stopped = false
    /// The document `stopLoading()` cut, and whether SwiftUI's last word was `onDisappear` (`ReaderWebController+Presence`).
    var stoppedDocument: ReaderDocument?, disappeared = false
    /// The web view has been in a window once; a disappearance before that is deferred (`+Presence`, #1590).
    var hasBeenInWindow = false
    /// The deferred leave of a reader that disappeared before its web view reached a window, and how long it waits for it.
    var pendingLeave: Task<Void, Never>?, leaveGrace: Duration = .milliseconds(400)
    /// The reading top (`ReaderScrollGeometry`, in the page's own points) a refresh restores;
    /// the insets may change before the next document is ready.
    private var savedReadingTop: CGFloat?
    /// The last post the ready page reported at the reading top, and where a reload after a process death lands (#1188).
    private var lastReportedPost: Int?, relandingPost: Int?
    /// The source of every image request in flight or waiting, and those a stop cut on the ready document: asked again when
    /// it comes back (#1187).
    private var inFlightSources: [ObjectIdentifier: String] = [:], cutImageSources: [String] = []
    private var appliedScrollID: Int?
    /// The page on screen kept over the web view while a refresh is put back in place, and the longest it stays when no
    /// restore lands (#1421, `+RefreshCover`; tests set the limit).
    var refreshCover: ReaderRefreshCover?, refreshCoverLimit: Duration = .seconds(3)
    /// Bounds a load that never reports ready (`+LoadGuard`, #2030), and how it is timed (tests drive it).
    var loadGuard: Task<Void, Never>?
    var loadGuardClock: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    /// Holds a new document's landing or restore until WebKit has reset its scroll view (#772).
    let resetWatch = WebKitResetWatch()
    private var running: [ObjectIdentifier: Task<Void, Never>] = [:]
    private var waiting: [(key: ObjectIdentifier, start: () -> Void)] = []
    /// Third-party image URLs the user tapped in the current document, as `reader.js` reported them. Consent lives here,
    /// never in the image URL: the page's own markup can name the `hfrreader:` scheme (an `img` or a CSS `url()`), and
    /// WebKit's preload scanner requests it before `reader.js` runs.
    private(set) var consented: Set<String> = []
    /// Image requests of the current document and whether the policy let them through (tests read it).
    private(set) var imageRequests: [(requested: URL, allowed: Bool)] = []
    /// Main-frame loads this controller started (a reload after a failure or a process death counts): one open is one load (#1590).
    private(set) var pageLoads = 0

    /// Creates the web view. `autoLoadsThirdPartyImages` is read for every page and every image request.
    init(imageFetcher: ReaderImageFetcher, autoLoadsThirdPartyImages: @escaping @Sendable () -> Bool) {
        self.imageFetcher = imageFetcher
        self.autoLoadsThirdPartyImages = autoLoadsThirdPartyImages
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.dataDetectorTypes = []
        configuration.allowsInlineMediaPlayback = false
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.upgradeKnownHostsToHTTPS = true
        let proxy = ReaderSchemeProxy()
        configuration.setURLSchemeHandler(proxy, forURLScheme: TopicHTMLBuilder.scheme)
        let messages = ReaderMessageProxy()
        configuration.userContentController.addScriptMessageHandler(messages, contentWorld: Self.world, name: Self.channel)
        webView = QuoteMenuWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.onQuoteSelection = { [weak self] bold in self?.requestSelectionQuote(bold: bold) }
        webView.onWindowChange = { [weak self] inWindow in self?.windowDidChange(inWindow: inWindow) }
        installUserScripts()
        proxy.owner = self
        messages.owner = self
        webView.navigationDelegate = self
        webView.uiDelegate = self
        // True so WebKit consults `contextMenuConfigurationForElement` (our menu, no preview).
        webView.allowsLinkPreview = true
        webView.isInspectable = false
        webView.isOpaque = false
        webView.backgroundColor = .systemBackground
        trackUnderPageBackground()
        configureScrollEdges()
        messageMenu.attach(to: webView)
    }

    /// Shows `document` unless it is already the one shown. Nothing happens for nil (the screen shows its own state). A document
    /// whose load `stopLoading()` cut before it was ready is no longer the one shown, so showing it again loads it (issue #566).
    func show(_ document: ReaderDocument?) {
        guard let document else { return }
        guard !stopped else {
            ReaderLog.debug("show skipped token=\(document.token): stopped")
            return
        }
        guard document.token != self.document?.token else {
            if !cutImageSources.isEmpty, readyToken == document.token { retryCutImages() }
            ReaderLog.debug("show skipped token=\(document.token) ready=\(readyToken == document.token)")
            return
        }
        ReaderLog.debug("show loads token=\(document.token)")
        savedReadingTop = document.keepsScrollPosition ? readingTop : nil
        // A refresh away from the page's top keeps the page on screen until the new one stands there (#1421).
        coverIfRefreshing(document, keeping: savedReadingTop, overReadyPage: readyToken != nil && readyToken == self.document?.token)
        lastReportedPost = nil
        relandingPost = nil
        cutImageSources = []
        inFlightSources.removeAll()
        resetWatch.stop()
        self.document = document
        readyToken = nil
        reloadedAfterFailure = false
        imageRequests.removeAll()
        consented.removeAll()
        loadPage(document)
    }

    /// Starts the main-frame navigation of `document`, remembered to tell its failures from those of another navigation.
    func loadPage(_ document: ReaderDocument) {
        pageLoads += 1
        (touchStartedInScroller, isSelectingText) = (false, false) // a reloaded page (its process died) never says « no longer »
        pageNavigation = webView.load(URLRequest(url: Self.pageURL(token: document.token)))
        startLoadGuard(for: document)
    }

    /// Scrolls to a message of the shown document, once per request.
    func apply(_ request: ScrollRequest?) {
        guard let request, request.id != appliedScrollID, request.token == document?.token else { return }
        appliedScrollID = request.id
        scroll(to: request.anchor)
    }

    /// Stops the page and every image download in flight (the screen goes away). A document that was not ready yet is
    /// forgotten, so the next `show` of it loads it again (issue #566); a ready one keeps its place, and the pictures the stop
    /// cut are asked again when it is shown again (#1187).
    func stopLoading() {
        let wasReady = document != nil && readyToken == document?.token
        ReaderLog.debug("stopLoading token=\(document?.token ?? -1) ready=\(wasReady)")
        // Read before WebKit stops the scheme tasks: the pictures of a page kept on screen are asked again on return.
        if wasReady { cutImageSources += inFlightSources.values }
        inFlightSources.removeAll()
        webView.stopLoading()
        endLoadGuard()
        uncoverRefresh()
        stopped = true
        stoppedDocument = document
        pageNavigation = nil
        if !wasReady {
            document = nil
            readyToken = nil
        }
        for task in running.values { task.cancel() }
        running.removeAll()
        waiting.removeAll()
    }

    // MARK: - Messages from reader.js

    func receive(_ message: WKScriptMessage) -> Any? {
        guard message.frameInfo.isMainFrame, let decoded = try? ReaderBridgeMessage.decode(message.body) else { return nil }
        guard let document, decoded.token == document.token else {
            if case .ready = decoded.message {
                ReaderLog.debug("ready dropped token=\(decoded.token) shown=\(self.document?.token ?? -1)")
            }
            return nil
        }
        return handle(decoded.message, in: document)
    }

    /// What the page says of itself: its end on screen (#820), whether the last touch began in a sideways block (#672), whether a
    /// text is selected (#534), and its pictures loaded (#2030).
    private func flagReported(_ message: ReaderBridgeMessage, token: Int) -> Any? {
        switch message {
        case .edge(let atBottom): return pageEndReported(atBottom, token: token)
        case .scroller(let inside): touchStartedInScroller = inside
        case .selecting(let active): isSelectingText = active
        case .loaded: events.loaded(token)
        default: break
        }
        return nil
    }

    /// Acts on a decoded message of the shown document. `receive` is the entry point of the page (main frame and token checked
    /// first); this one is internal only so tests can drive the actions without a web view round trip.
    func handle(_ message: ReaderBridgeMessage, in document: ReaderDocument) -> Any? {
        if ignoresPageTaps, message.isTapAction { return nil }
        switch message {
        case .images(let urls):
            return decisions(for: urls)
        case .tap(let url):
            return ignoresPageTaps ? false : recordTap(url)
        case .ready:
            documentIsReady(document, token: document.token)
            return nil
        case .position(let post):
            positionReported(post, token: document.token)
            return nil
        case .edge, .scroller, .selecting, .loaded: return flagReported(message, token: document.token)
        case .quote(let post, let text, let bold):
            events.quote(post, text, bold, document.token)
            return nil
        case .smiley:
            openTapped(message, token: document.token)
            return nil
        case .menu(let post, let source, let anchor):
            // `getBoundingClientRect` counts from the bars' edge (`obscuredContentInsets`): the view starts above it.
            let anchor = anchor?.offsetBy(dx: 0, dy: obscuredInsets.top)
            events.menu(post, source, anchor, document.token)
            return nil
        case .image(let urls, let index, let link):
            return pictureTapped(urls: urls, index: index, link: link, token: document.token)
        }
    }

    private func positionReported(_ post: Int, token: Int) {
        // Reports before ready are dropped: a reload's page reports its top before it lands. A report between ready and the
        // landing is kept; only a second process death in that window would land on it (#1188).
        if readyToken == token { lastReportedPost = post }
        resetWatch.pageReportedPosition()
        events.position(post, token)
    }

    private func documentIsReady(_ document: ReaderDocument, token: Int) {
        // A size or a colour changed while this document was loading reached the previous one: set them again.
        applyDisplayState()
        let scrollView = webView.scrollView
        if let post = relandingPost { // after a process death: where the member was reading, not the flag message (#1188)
            resetWatch.perform(token: token, on: scrollView) { [weak self] in self?.scroll(to: post, landing: true) }
        } else if let anchor = document.anchor {
            resetWatch.perform(token: token, on: scrollView) { [weak self] in self?.scroll(to: anchor, landing: true) }
        } else if document.opensAtEnd {
            resetWatch.perform(token: token, on: scrollView) { [weak self] in self?.scrollToEnd() }
        } else if let readingTop = savedReadingTop {
            resetWatch.perform(token: token, on: scrollView) { [weak self] in self?.scroll(toReadingTop: readingTop) }
        }
        savedReadingTop = nil
        relandingPost = nil
        readyToken = token
        endLoadGuard()
        ReaderLog.debug("ready accepted token=\(token)")
        events.ready(token)
    }

    /// The shown document's navigation committed: WebKit resets the scroll view to its top at its next layer-tree commit, so
    /// the watch for that reset starts here (#772). Another navigation's commit changes nothing.
    func pageNavigationCommitted(_ navigation: WKNavigation?) {
        guard let document, let navigation, navigation === pageNavigation else { return }
        resetWatch.start(token: document.token, on: webView.scrollView)
    }

    /// The shown document's navigation failed before it was ready: it is loaded once more, then the failure is reported, so
    /// the screen never waits for a page that will not come (issue #566). Another navigation's failure (a link the policy
    /// refused, a document replaced or stopped since) changes nothing.
    func pageNavigationFailed(_ navigation: WKNavigation?, error: any Error) {
        let code = (error as NSError).code
        guard let document, let navigation, navigation === pageNavigation, readyToken != document.token else {
            ReaderLog.debug("navigation failure ignored code=\(code)")
            return
        }
        retryOrReport(document, reason: "navigation failed code=\(code)")
    }

    /// The content process died (memory pressure on a huge page, or iOS reclaiming a backgrounded app). A document already
    /// shown is loaded again and lands on the last message the page reported; one not ready yet follows the reload-once rule,
    /// so a page that kills the process every time ends on the retry, not a spinner.
    func contentProcessTerminated() {
        guard let document else { return }
        guard readyToken != document.token else {
            ReaderLog.debug("content process terminated token=\(document.token) ready=true: reloading")
            // The web view is blank again: the reload is a new load, under the same once rule, or its failure goes unseen. It
            // lands where the member was reading; the images tapped stay allowed (`consented`, same document) (#1188).
            relandingPost = lastReportedPost
            cutImageSources = [] // the reload asks for every picture again
            readyToken = nil
            reloadedAfterFailure = false
            loadPage(document)
            return
        }
        retryOrReport(document, reason: "content process terminated")
    }

    /// Loads the not-ready `document` once more, or reports it after a second failure (issue #566).
    private func retryOrReport(_ document: ReaderDocument, reason: String) {
        pageNavigation = nil
        guard reloadedAfterFailure else {
            ReaderLog.debug("\(reason) token=\(document.token): reloading")
            reloadedAfterFailure = true
            loadPage(document)
            return
        }
        ReaderLog.debug("\(reason) again token=\(document.token): reported")
        uncoverRefresh()
        endLoadGuard()
        events.failed(document.token)
    }
}

// MARK: - hfrreader: scheme

extension ReaderWebController {
    static func pageURL(token: Int) -> URL {
        URL(string: "\(TopicHTMLBuilder.scheme)://page/\(token)") ?? URL(fileURLWithPath: "/")
    }

    /// The page's own files: its one sheet, `reader.css`, legacy's (#1832, #1902), and legacy's two pictures for an image that
    /// failed (`photoDefaultfailmini.png`, `photoDefaultClic.png` for `reho.st`, #2030).
    private static let resources: [String: (data: Data, mimeType: String)] = {
        var files: [String: (data: Data, mimeType: String)] = [:]
        let names = [("reader", "css", "text/css"), ("photoDefaultfailmini", "png", "image/png"), ("photoDefaultClic", "png", "image/png")]
        for (name, type, mimeType) in names {
            if let url = Bundle.main.url(forResource: name, withExtension: type), let data = try? Data(contentsOf: url) {
                files["/\(name).\(type)"] = (data, mimeType)
            }
        }
        return files
    }()

    func start(_ task: any WKURLSchemeTask) {
        guard let url = task.request.url else { return fail(task) }
        switch url.host() {
        case "page":
            guard let document, url.lastPathComponent == String(document.token) else { return fail(task) }
            respond(task, url: url, data: Data(document.html.utf8), mimeType: "text/html", extra: [
                "Content-Security-Policy": TopicHTMLBuilder.contentSecurityPolicy, "Referrer-Policy": "no-referrer",
                "Cache-Control": "no-store"
            ])
        case "resource":
            guard let file = Self.resources[url.path()] else { return fail(task) }
            respond(task, url: url, data: file.data, mimeType: file.mimeType)
        case "image":
            startImage(task, url: url)
        default:
            fail(task)
        }
    }

    func stop(_ task: any WKURLSchemeTask) {
        let key = ObjectIdentifier(task)
        running[key]?.cancel()
        running[key] = nil
        inFlightSources[key] = nil
        waiting.removeAll { $0.key == key }
        startWaitingImages()
    }

    private func startImage(_ task: any WKURLSchemeTask, url: URL) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let source = items.first(where: { $0.name == "u" })?.value, let imageURL = URL(string: source) else {
            return fail(task)
        }
        // The decision is taken again here: the page's own markup could name this scheme, and only a tap the app
        // recorded consents to a third party, never to a blocked host.
        let origin = ImagePolicy.classify(imageURL)
        let autoLoads = autoLoadsThirdPartyImages()
        let decision = ImageDecision(origin: origin, autoLoadsThirdParty: autoLoads, tapped: consented.contains(source))
        if imageRequests.count < Self.maximumImages { imageRequests.append((imageURL, decision == .load)) }
        guard decision == .load else { return fail(task) }
        let key = ObjectIdentifier(task)
        let fetcher = imageFetcher
        // A redirect may reach a third party when this image was one, or when the setting loads third parties anyway.
        let allowsThirdParty = origin == .thirdParty || autoLoads
        let start = { [weak self] in
            guard let self else { return }
            self.running[key] = Task { [weak self] in
                let result: Result<(data: Data, mimeType: String), ReaderImageFetcher.Failure>
                do throws(ReaderImageFetcher.Failure) {
                    result = .success(try await fetcher.image(at: imageURL, allowsThirdParty: allowsThirdParty))
                } catch {
                    result = .failure(error)
                }
                guard let self, self.running.removeValue(forKey: key) != nil else { return }
                self.inFlightSources[key] = nil
                switch result {
                case .success(let image): self.respond(task, url: url, data: image.data, mimeType: image.mimeType)
                case .failure: self.fail(task)
                }
                self.startWaitingImages()
            }
        }
        inFlightSources[key] = source
        waiting.append((key, start))
        startWaitingImages()
    }

    /// Starts waiting downloads while fewer than `maximumConcurrentImages` run.
    private func startWaitingImages() {
        while running.count < Self.maximumConcurrentImages, !waiting.isEmpty {
            waiting.removeFirst().start()
        }
    }

    private func respond(_ task: any WKURLSchemeTask, url: URL, data: Data, mimeType: String, extra: [String: String] = [:]) {
        // Images and the stylesheet stay in WebKit's memory cache (the non-persistent store keeps nothing on disk), so a
        // page full of the same smileys asks the client once per URL.
        var headers = ["Content-Type": mimeType, "Content-Length": String(data.count), "Cache-Control": "private, max-age=3600"]
        headers.merge(extra) { _, new in new }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)
            ?? URLResponse(url: url, mimeType: mimeType, expectedContentLength: data.count, textEncodingName: nil)
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    private func fail(_ task: any WKURLSchemeTask) {
        task.didFailWithError(URLError(.resourceUnavailable))
    }
}

extension ReaderWebController {
    /// The user tapped a placeholder: consent for that exact URL, third-party only, in this document only.
    fileprivate func recordTap(_ text: String?) -> Bool {
        guard let text, let url = URL(string: text), ImagePolicy.classify(url) == .thirdParty,
              consented.count < Self.maximumImages else { return false }
        consented.insert(text)
        return true
    }
}

// MARK: - Pictures cut by a stop (#1187)

extension ReaderWebController {
    /// The ready document is shown again after a stop that cut picture loads: the page asks for exactly those again, where
    /// they are (an image that failed into its placeholder comes back), so the page keeps its place and nothing else is fetched.
    fileprivate func retryCutImages() {
        let sources = Array(Set(cutImageSources))
        cutImageSources = []
        ReaderLog.debug("show retries \(sources.count) cut image(s) token=\(document?.token ?? -1)")
        run("window.hfrReader.retryImages(sources); return true;", arguments: ["sources": sources])
    }
}
