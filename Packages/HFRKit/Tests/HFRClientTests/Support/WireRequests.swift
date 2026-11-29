import Foundation
import HFRNetwork

/// What a request costs on the wire (#1504). The transports of these tests do not play HFR's redirects: `forum2.php` is
/// answered with the page at its final URL in one scripted exchange, but HFR answers it with a 301 first (HFR-PROTOCOL R5:
/// one hop for the id form with a sub-category in the request, two when it names none and the topic has one; each hop on a new
/// connection, #1388). One hop is counted: the least the real server costs, so a count that drops is a real drop. A canonical
/// path is served in place (`R298a`) and costs one.
enum WireRequests {
    /// Requests the server sees for `request`.
    static func cost(of request: HTTPRequest) -> Int {
        request.url.path == "/forum2.php" ? 2 : 1
    }

    /// Requests the server sees for all of `requests`.
    static func count(_ requests: [HTTPRequest]) -> Int {
        requests.reduce(0) { $0 + cost(of: $1) }
    }
}

/// A scripted forum that serves one capture's HTML for every topic page, at the canonical URL of the page asked for
/// (`<stem>_<page>.htm`, a sub-category topic as `R24`'s), and counts the wire requests with `WireRequests`.
actor WireCountingForum: HTTPTransport {
    private let html: String
    private let maxPage: Int
    /// Every request received, in order.
    private(set) var requests: [HTTPRequest] = []

    /// Serves `html` for pages 1 through `maxPage`; a later page is answered with the last one (`R24`).
    init(html: String, maxPage: Int = .max) {
        self.html = html
        self.maxPage = maxPage
    }

    var wireCount: Int { WireRequests.count(requests) }

    func perform(_ request: HTTPRequest) async throws(NetworkError) -> HTTPResponse {
        requests.append(request)
        let asked = Self.page(of: request.url)
        let url = URL(string: "https://forum.hardware.fr/hfr/Cuisine/pizza-maison-sujet_28563_\(min(asked, maxPage)).htm")
        return HTTPResponse(
            statusCode: 200, headers: ["Content-Type": "text/html; charset=utf-8"],
            url: url ?? request.url, body: Data(html.utf8)
        )
    }

    /// The page a request names: `page=` of the id form, or the `_<page>.htm` of a canonical path.
    static func page(of url: URL) -> Int {
        if let match = url.path.wholeMatch(of: /.*_([0-9]+)\.htm/), let page = Int(match.output.1) { return page }
        let query = url.query(percentEncoded: true) ?? ""
        let value = query.split(separator: "&").first { $0.hasPrefix("page=") }.map { String($0.dropFirst(5)) }
        return value.flatMap { Int($0) } ?? 1
    }
}
