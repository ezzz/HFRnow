import UIKit

/// The page on screen, kept over the web view while a refresh's new document is put where the reader was (#1421).
@MainActor
final class ReaderRefreshCover {
    /// The document whose restore the cover waits for.
    let token: Int
    let view: UIView
    /// Watches the scroll view once the page has scrolled, until it shows the restored place too.
    var observation: NSKeyValueObservation?

    init(token: Int, view: UIView) {
        self.token = token
        self.view = view
    }

    /// Takes the cover away. The observation is invalidated, not released: this can run inside its own callback.
    func remove() {
        observation?.invalidate()
        view.removeFromSuperview()
    }
}

/// A refresh replaces the document, and WebKit shows the new one at its top before the restore can run: it resets the scroll
/// view at the new document's first layer-tree commit, which paints, and the page scrolls only once that reset has reached it
/// (`WebKitResetWatch`, #995). From the page's end, the top flashed by before the reader came back (#1421). The page on screen is
/// kept as a snapshot over the web view until the new document stands where the reader was, so the reset and the restore happen
/// out of sight. Legacy hid the web view while a document loaded and restored after revealing it (`MessagesView.swift:1315,
/// 1475-1492, 1570-1575` @ 87fe0d1c): its blank-then-jump is not ported.
extension ReaderWebController {
    /// The accessibility identifier of the refresh cover (tests find it in the web view's subviews).
    static let refreshCoverID = "reader.refreshCover"

    /// Shows `document` with no cover, or covered when it is a refresh restoring a reading top below the page's top (`top`)
    /// over a page that was ready: at the top there is nothing to hide, and a page not ready yet is not the reader's.
    func coverIfRefreshing(_ document: ReaderDocument, keeping top: CGFloat?, overReadyPage: Bool) {
        uncoverRefresh()
        if let top, top > 1, overReadyPage { coverForRefresh(token: document.token) }
    }

    /// Covers the web view with what it shows now, for the refresh of document `token`. The cover takes the touches meant for
    /// the page while it stays, so the member cannot scroll a page they do not see; it goes after `refreshCoverLimit` at the
    /// latest (a page that never answers).
    func coverForRefresh(token: Int) {
        uncoverRefresh()
        let cover = webView.snapshotView(afterScreenUpdates: false) ?? UIView()
        // Opaque, so the new document never shows through the snapshot. Over Noël abusé's drawn backdrop the page is transparent:
        // the cover is its plain `background` for the refresh's moment, without the faint art (#1617).
        cover.backgroundColor = theme.readerOpaqueBackground.resolvedColor(with: webView.traitCollection)
        cover.frame = webView.bounds
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        cover.accessibilityIdentifier = Self.refreshCoverID
        webView.addSubview(cover)
        refreshCover = ReaderRefreshCover(token: token, view: cover)
        let limit = refreshCoverLimit
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: limit)
            self?.uncoverRefresh(token: token)
        }
    }

    /// The restore of document `token` ran in the page, now at `scrollY` (nil: it did not scroll, the member took the page
    /// first). The cover goes once the scroll view shows that place too: the page's scroll reaches it at a later commit.
    func refreshRestored(token: Int, scrollY: Double?) {
        guard let cover = refreshCover, cover.token == token else { return }
        guard let scrollY, !shows(scrollY) else { return uncoverRefresh() }
        cover.observation = webView.scrollView.observe(\.contentOffset) { [weak self, weak cover] _, _ in
            MainActor.assumeIsolated {
                guard let self, let cover, self.refreshCover === cover, self.shows(scrollY) else { return }
                self.uncoverRefresh()
            }
        }
    }

    /// Takes the cover away, only the one of document `token` when given.
    func uncoverRefresh(token: Int? = nil) {
        guard let cover = refreshCover, token == nil || cover.token == token else { return }
        cover.remove()
        refreshCover = nil
    }

    /// The scroll view's reading top is the page's `scrollY` (both in CSS pixels from the bars' edge).
    private func shows(_ scrollY: Double) -> Bool {
        abs(Double(readingTop) - scrollY) <= 1
    }
}
