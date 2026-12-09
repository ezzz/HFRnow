import Foundation

/// What the reader does with a link the user tapped (LOT-137).
enum ReaderLinkAction: Equatable, Sendable {
    /// A topic or private message page of the forum: opened in the app, at its page and post (`TopicReaderModel.follow`).
    case reader(ReaderTarget)
    /// A member's public profile (`/hfr/profil-<id>.htm`): the profile sheet (LOT-116), as legacy
    /// `OnlineMessagesTableViewController.m:1953-1964` at `2440d79` opened `ProfilViewController`.
    case profile(memberID: Int)
    /// Anything else: a web link, opened by the one rule of `WebLinkAction` (#1547).
    case web(WebLinkAction)

    /// Safari's view inside the app.
    static func inAppBrowser(_ url: URL) -> ReaderLinkAction { .web(.inAppBrowser(url)) }
    /// The system's default browser.
    static func defaultBrowser(_ url: URL) -> ReaderLinkAction { .web(.defaultBrowser(url)) }
    /// Not an `http(s)` link: nothing happens.
    static var ignored: ReaderLinkAction { .web(.ignored) }
}
