import UIKit

/// Scrolling the reader's page. The web view runs under the bars and banners (LOT-186, M4 Liquid Glass): what covers it is
/// handed to WebKit and to the scroll view, so the first message opens below the bar, the last one scrolls above the bottom
/// bar, a landing and the topmost message (LOT-111) count from the bar's edge, and the bars' scroll edge effect replaces the
/// opaque fills.
extension ReaderWebController {
    /// `landing` keeps the message at the top while late images load (a document's own anchor); a request inside the shown
    /// document only jumps there. The page scrolls two frames later, past WebKit's reset to the top (`reader.js`, #642); a
    /// landing also waits for the page to show what the scroll view shows now (`from`, #995).
    func scroll(to anchor: Int, landing: Bool = false) {
        if landing {
            run("return window.hfrReader.landOnPost(n, from);", arguments: ["n": anchor, "from": agreementTop])
        } else {
            run("return window.hfrReader.scrollToPost(n);", arguments: ["n": anchor])
        }
    }

    /// Lands on the end of the page and keeps it on screen while late images load (a document that `opensAtEnd`).
    func scrollToEnd() {
        run("return window.hfrReader.landOnEnd(from);", arguments: ["from": agreementTop])
    }

    /// The scroll view's insets and top edge, set once when the controller is made.
    func configureScrollEdges() {
        // Insets come from the SwiftUI layout (`obscuredInsets`): UIKit's safe area does not see the reader's banners.
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        // #1120: a UIKit scroll view does not read SwiftUI's `scrollEdgeEffectStyle`: the reader's top bar gets the same soft edge.
        webView.scrollView.topEdgeEffect.style = .soft
    }

    /// Applies `obscuredInsets`, keeping the content at the bars' edge in place: a banner shown above the page does not hide
    /// the message the reader was on.
    func applyObscuredInsets(from old: UIEdgeInsets) {
        let scrollView = webView.scrollView
        let offsetY = ReaderScrollGeometry.offsetY(keeping: scrollView.contentOffset.y, from: old.top, to: obscuredInsets.top)
        webView.obscuredContentInsets = obscuredInsets
        scrollView.contentInset = obscuredInsets
        scrollView.verticalScrollIndicatorInsets = obscuredInsets
        scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: offsetY)
    }

    /// The content position at the lower edge of the top bars (`ReaderScrollGeometry.readingTop`), in CSS pixels: the scroll
    /// view counts a pinch-zoomed page in points `zoomScale` times larger (its bars' inset is not scaled), while
    /// `window.scrollTo`, which restores it after a refresh, takes CSS pixels at any scale (#587).
    var readingTop: CGFloat {
        let top = ReaderScrollGeometry.readingTop(offsetY: webView.scrollView.contentOffset.y, obscuredTop: obscuredInsets.top)
        return ReaderScrollGeometry.layoutY(readingTop: top, zoomScale: webView.scrollView.zoomScale)
    }

    /// The end of the page is on screen or less than one screen below: where a sent reply lands (#2032).
    var isNearPageEnd: Bool {
        let scrollView = webView.scrollView
        return ReaderScrollGeometry.isNearEnd(
            contentHeight: scrollView.contentSize.height, offsetY: scrollView.contentOffset.y, viewHeight: scrollView.bounds.height,
            obscuredTop: obscuredInsets.top, obscuredBottom: obscuredInsets.bottom
        )
    }

    /// What the page must show before an app scroll runs (`afterAgreement` in `reader.js`, #995): the reading top now, or
    /// `NSNull` while the member moves the scroll view (`WebKitResetWatch.userScrolls`, the one predicate and test seam), whose
    /// reading top is then a moving value the page would never match (the page then scrolls after its two frames, as before
    /// #995).
    var agreementTop: Any {
        resetWatch.userScrolls(webView.scrollView) ? NSNull() : Double(readingTop)
    }

    /// Scrolls so that `readingTop` is at the lower edge of the top bars, whatever they cover now (a refresh's restore). The
    /// page scrolls itself: WebKit counts `scrollY` from the bars' edge once `obscuredContentInsets` is set (`scrollY` is the
    /// reading top, `ReaderInsetsWebTests`), and a native `setContentOffset` at DOMContentLoaded is undone by the new
    /// document's first layout. The page scrolls two frames later, past WebKit's reset to the top (issue #642), and once it shows
    /// what the scroll view shows now (`from`): a reset that reached the scroll view first is on its way to the page (#995).
    /// The page answers once it scrolled, with its `scrollY` (null when the member took it first): a refresh cover then goes
    /// (#1421). The answer holds the controller weakly (#772).
    func scroll(toReadingTop readingTop: CGFloat) {
        let token = document?.token
        webView.callAsyncJavaScript(
            "return window.hfrReader.restoreScroll(y, from);",
            arguments: ["y": Double(max(0, readingTop)), "from": agreementTop], in: nil, in: Self.world
        ) { [weak self] result in
            guard let self, let token else { return }
            refreshRestored(token: token, scrollY: (try? result.get() as? NSNumber)?.doubleValue)
        }
    }
}
