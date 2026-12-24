import Foundation
import HFRModels
import HFRParsing

/// Which topic page the reader shows, and the message to scroll to.
struct ReaderTarget: Hashable, Sendable {
    /// How the page is requested.
    enum Source: Hashable, Sendable {
        /// `forum2.php` with the topic's category and number (HFR redirects it to the canonical page). The only source since
        /// LOT-137: a canonical path is read by LOT-095's router, which knows its category, and is never fetched as the
        /// link wrote it.
        case topic(TopicID)
        /// The quote view of one message (`quote_only=1`, #1039): the posts that quote it, in place, without a pager. Asked for as
        /// capture `R126a` shows it, rebuilt from the link's values, never fetched as the link wrote it.
        case quotingMessages(HFRQuotingLink)
    }

    var source: Source
    /// Page to show, 1-based.
    var page: Int
    /// Message number to scroll to once the page is shown (the `#t<numreponse>` anchor), nil for the top.
    var anchor: Int?
    /// The message of a `numreponse=M` link (bookmarks, AQ, permalinks): HFR picks the page that holds it and redirects
    /// there (`R25`), so the link's `page=` is not that page and `page` is only a placeholder (issue #106).
    var numreponse: Int?
    /// The URL HFR served the shown page of this topic at (`ReaderPage.pageURL`): another page is asked for at its canonical path
    /// rather than through `forum2.php` and its redirects (#1394; the engine checks it, `HFREndpoint.topicPage(topic:page:servedAt:)`).
    /// Only a served page sets it, never a link.
    var servedPage: URL?

    /// Creates a target; pages below 1 become 1.
    init(source: Source, page: Int = 1, anchor: Int? = nil, numreponse: Int? = nil, servedPage: URL? = nil) {
        self.source = source
        self.page = max(1, page)
        self.anchor = anchor
        self.numreponse = numreponse
        self.servedPage = servedPage
    }

    /// The page a topic row resumes at: the flag link (last read position, with its anchor) when the row has one, else the
    /// row's own link. Favourites rows already hold their resume link in `path` (LOT-024). A tap on a list row goes through
    /// `TopicOpenPolicy`, which sends some rows to their last post instead (#1715).
    init?(opening topic: TopicSummary) {
        let link = topic.flagPath ?? topic.path
        if let target = ReaderTarget(link: link, fallbackTopic: topic.topicID) {
            self = target
        } else if let topicID = topic.topicID {
            self.init(source: .topic(topicID), page: topic.currentPage ?? 1)
        } else {
            return nil
        }
    }

    /// The target of a forum link, nil when the link is not a topic or private message page of the forum. LOT-095's router
    /// is the only link parser (LOT-137): page and anchor are kept, so a post link opens its page at the post (issue #106),
    /// and a link naming a message lets HFR pick its page (R25). `fallbackTopic` is the topic the caller already knows (a
    /// list row): a canonical path of that same topic number opens it even when its forum segment is not in the catalogue
    /// (#125), because the request is then built from the known topic, never from the link.
    init?(link: String, fallbackTopic: TopicID? = nil) {
        guard let url = Self.forumURL(link) else { return nil }
        switch HFRLinkRoute.route(for: url) {
        case .topic(let routed), .privateMessageThread(let routed):
            self.init(routed)
        default:
            // The path alone is read: a `-sujet_N_P.htm` in the query or fragment never names a page.
            guard let fallbackTopic, let canonical = HFRURL.canonicalTopicPath(in: url.path(percentEncoded: true)),
                  canonical.topic == fallbackTopic.topic
            else { return nil }
            self.init(source: .topic(fallbackTopic), page: canonical.page, anchor: HFRURL.anchorPostNumber(in: url.absoluteString))
        }
    }

    /// The target of a routed topic link: its page, or, when it names a message, no page (HFR serves the message's page).
    init(_ link: HFRTopicLink) {
        if let message = link.numreponse {
            self.init(source: .topic(link.id), anchor: link.scrollTarget, numreponse: message)
        } else {
            self.init(source: .topic(link.id), page: link.page ?? 1, anchor: link.anchorPostNumber)
        }
    }

    /// The same topic at another page, anchor dropped; the served page is kept, so the page is one request (#1394).
    func atPage(_ page: Int) -> ReaderTarget {
        ReaderTarget(source: source, page: page, servedPage: servedPage)
    }

    /// `link` as an `https` URL of the forum host on the default port; nil for anything else (another host, an explicit
    /// port, user info). Links the reader fetches with the session must stay on the forum origin (LESSONS 37, 43).
    static func forumURL(_ link: String) -> URL? {
        guard let resolved = HFRURL.absolute(link), resolved.host() == HFRURL.forumHost,
              var components = URLComponents(url: resolved, resolvingAgainstBaseURL: false),
              components.port == nil else { return nil }
        components.scheme = "https"
        return components.url
    }
}
