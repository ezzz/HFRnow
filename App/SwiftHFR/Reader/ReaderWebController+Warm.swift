import Foundation

/// Starts the web view's work while the page is fetched (#1507). The content process, the scheme handler, the stylesheet and
/// `reader.js` used to start only when the fetched page was handed to the web view, after the request and the parse, at every
/// topic opened; a minimal document of the app's own scheme, loaded at creation, makes them wait for the page instead.
extension ReaderWebController {
    /// The warm document's URL (`TopicHTMLBuilder.warmDocument`), served by the scheme handler.
    static var warmURL: URL {
        URL(string: "\(TopicHTMLBuilder.scheme)://page/warm") ?? URL(fileURLWithPath: "/")
    }

    /// Loads the warm document. Its navigation is not `pageNavigation`, so its commit or failure counts for no document, and the
    /// page's own `load` replaces it, cancelled or finished. Nothing of the forum is requested: the page is still fetched once,
    /// when the member opens it (E25).
    func warmUp() {
        ReaderLog.debug("warm load")
        webView.load(URLRequest(url: Self.warmURL))
    }
}
