import Foundation
import HFRParsing
import WebKit

/// Navigation: the web view never leaves the document, and a failed load of the shown one is retried, then reported (#566).
extension ReaderWebController: WKNavigationDelegate, WKUIDelegate {
    func webView(
        _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        let url = navigationAction.request.url
        if url == Self.warmURL, navigationAction.targetFrame?.isMainFrame == true, navigationAction.navigationType == .other {
            return decisionHandler(.allow)
        }
        if let url, let document, navigationAction.targetFrame?.isMainFrame == true,
           url == Self.pageURL(token: document.token), navigationAction.navigationType == .other {
            return decisionHandler(.allow)
        }
        decisionHandler(.cancel)
        if let url, navigationAction.navigationType == .linkActivated { route(link: url) }
    }

    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url { route(link: url) }
        return nil
    }

    /// Hands a tapped link to the app, unless a composer is open over the page (#653): the web view never navigates either way.
    /// A YouTube video link tries the YouTube app first whatever the « Vidéos » setting, as its card does (#1564, `openVideoLink`).
    func route(link url: URL) {
        guard !ignoresPageTaps else { return }
        if let video = YouTubeLinkDetector.video(for: url) { return openVideoLink(video) }
        events.link(url)
    }

    /// The shown document's navigation committed: WebKit resets the scroll view to its top at the next layer-tree commit (#772).
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation?) {
        pageNavigationCommitted(navigation)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        contentProcessTerminated()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation?, withError error: any Error) {
        pageNavigationFailed(navigation, error: error)
    }

    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation?, withError error: any Error
    ) {
        pageNavigationFailed(navigation, error: error)
    }
}

/// Breaks the retain cycle configuration → handler → controller → web view → configuration.
@MainActor
final class ReaderSchemeProxy: NSObject, WKURLSchemeHandler {
    weak var owner: ReaderWebController?

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        guard let owner else { return urlSchemeTask.didFailWithError(URLError(.cancelled)) }
        owner.start(urlSchemeTask)
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        owner?.stop(urlSchemeTask)
    }
}

/// Same for the message channel, which `WKUserContentController` retains strongly.
@MainActor
final class ReaderMessageProxy: NSObject, WKScriptMessageHandlerWithReply {
    weak var owner: ReaderWebController?

    func userContentController(
        _ userContentController: WKUserContentController, didReceive message: WKScriptMessage
    ) async -> (Any?, String?) {
        (owner?.receive(message), nil)
    }
}
