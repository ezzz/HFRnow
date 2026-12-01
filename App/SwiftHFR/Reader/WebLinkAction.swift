import Foundation

/// What a tapped web link does, written once (#1547, family W of #836): the reader, the profile, the static pages and the filtered
/// posts open a web link through it. « Navigateur par défaut » (LOT-119) picks the browser; a link that is not `http(s)` does nothing.
/// A YouTube video link tries the YouTube app first, in the web controller, before it reaches this rule (#1564).
enum WebLinkAction: Equatable, Sendable {
    /// Safari's view inside the app (`SFSafariViewController`, LOT-071 T8).
    case inAppBrowser(URL)
    /// The system's default browser ("Navigateur par défaut", LOT-119).
    case defaultBrowser(URL)
    /// Not an `http(s)` link: nothing happens.
    case ignored

    /// The action for `url` under the « Navigateur par défaut » setting.
    init(url: URL, defaultBrowser: Bool) {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else {
            self = .ignored
            return
        }
        self = defaultBrowser ? .defaultBrowser(url) : .inAppBrowser(url)
    }
}
