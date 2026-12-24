import WebKit

/// The web view that draws one SVG (#678). It loads the page it is given and refuses every other navigation.
final class ViewerSVGWebView: WKWebView, WKNavigationDelegate {
    /// The SVG could not be shown.
    var onFailure: () -> Void = {}
    /// The page of the current SVG has loaded.
    var isLoaded: Bool { finishedLoads > 0 }
    /// Loads finished since `show(_:)`: 1, the page's own, unless another navigation got through.
    private(set) var finishedLoads = 0
    /// Navigations refused since `show(_:)`.
    private(set) var refusedNavigations = 0
    private var shownData: Data?
    /// One navigation is allowed per `show(_:)`, the page's own.
    private var isLoadExpected = false

    init() {
        super.init(frame: .zero, configuration: ViewerSVG.makeConfiguration())
        navigationDelegate = self
        isOpaque = false
        backgroundColor = .clear
        scrollView.backgroundColor = .clear
        scrollView.contentInsetAdjustmentBehavior = .never
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Shows `data`, once.
    func show(_ data: Data) {
        guard data != shownData else { return }
        shownData = data
        finishedLoads = 0
        refusedNavigations = 0
        isLoadExpected = true
        loadHTMLString(ViewerSVG.page(for: data), baseURL: nil)
    }

    func webView(
        _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        guard isLoadExpected, navigationAction.targetFrame?.isMainFrame == true else {
            refusedNavigations += 1
            return decisionHandler(.cancel)
        }
        isLoadExpected = false
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) { finishedLoads += 1 }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) { loadFailed() }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: any Error) {
        loadFailed()
    }

    /// A file WebKit cannot survive ends its process with no other callback: without this the screen would stay black.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { onFailure() }

    /// A navigation refused after the page is there is no failure of the picture.
    private func loadFailed() {
        if !isLoaded { onFailure() }
    }
}
