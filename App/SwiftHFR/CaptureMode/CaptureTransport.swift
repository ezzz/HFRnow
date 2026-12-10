#if DEBUG
import Foundation
import HFRNetwork

/// The transport of the capture mode (#1826): serves the pages of `CapturePages` and refuses everything else, so no request leaves
/// the device. It never opens a connection: a request for a host other than the forum, or over plain HTTP, fails at once with
/// `NetworkError.invalidRequest`, whoever asks (the pages, the avatars, the images of the reader).
struct CaptureTransport: HTTPTransport {
    /// The page a forum URL stands for.
    enum Page: Equatable, CaseIterable {
        case home, topicList, topicPage, privateList, privateThread
    }

    /// The only host a capture answers for; the exchange itself stays in memory.
    static let forumHost = "forum.hardware.fr"
    /// What the topic page redirects to, as HFR redirects `forum2.php` to the canonical page (HFR-PROTOCOL R5): the page of the
    /// fixture is its last one, 513.
    static let canonicalTopicURL = URL(string: "https://forum.hardware.fr/hfr/apple/notre-setup-bureau-sujet_9800101_513.htm")

    /// The page `url` asks for: the same shapes the endpoints build (`HFREndpoint`) and the paths the lists link to.
    static func page(for url: URL) -> Page? {
        let path = url.path(percentEncoded: true)
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let isPrivate = query.contains { $0.name == "cat" && $0.value == "prive" }
        switch path {
        case "", "/": return .home
        case "/forum1.php": return isPrivate ? .privateList : .topicList
        case "/forum1f.php": return .topicList
        case "/forum2.php": return isPrivate ? .privateThread : .topicPage
        default: break
        }
        if path.contains("/liste_sujet-") { return .topicList }
        if path.wholeMatch(of: /.*-sujet_[0-9]+_[0-9]+\.htm/) != nil { return .topicPage }
        return nil
    }

    /// The page text of `page`.
    static func text(of page: Page) -> String {
        switch page {
        case .home: CapturePages.home
        case .topicList: CapturePages.topicList
        case .topicPage: CapturePages.topicPage
        case .privateList: CapturePages.privateList
        case .privateThread: CapturePages.privateThread
        }
    }

    func perform(_ request: HTTPRequest) async throws(NetworkError) -> HTTPResponse {
        guard request.url.scheme == "https", request.url.host() == Self.forumHost else {
            throw .invalidRequest(reason: "Capture mode serves the forum's pages only; no request leaves the device")
        }
        guard let page = Self.page(for: request.url), request.method == .get else {
            return HTTPResponse(statusCode: 404, url: request.url)
        }
        // A topic page is served at its canonical address, as HFR redirects to it; a private thread is served in place.
        let finalURL = page == .topicPage ? (Self.canonicalTopicURL ?? request.url) : request.url
        return HTTPResponse(
            statusCode: 200, headers: ["Content-Type": "text/html; charset=utf-8"], url: finalURL,
            body: Data(Self.text(of: page).utf8)
        )
    }
}
#endif
