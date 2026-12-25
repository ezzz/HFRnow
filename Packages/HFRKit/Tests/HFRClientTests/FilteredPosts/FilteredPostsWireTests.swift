// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
import Testing
@testable import HFRClient

/// #1504: the page walk of the post filter asks each page after the first at the canonical path of the page just served
/// (#1394), so a run over P pages costs P + 1 requests on the wire, not 2P (`forum2.php` answers a 301 first, R5).
@Suite("Post filter: requests on the wire (#1504)")
struct FilteredPostsWireTests {
    private static let pizza = TopicID(category: .forum(13), topic: 28563)
    private static let keepsNothing = FilteredPostsCriteria(minimumQuoteCount: 1_000)

    @Test("Five pages and the probe past the end: the first page by id, every later one at the served canonical path")
    func laterPagesAreCanonical() async throws {
        let forum = WireCountingForum(html: try Capture.page("R20-topic-p1-anon"), maxPage: 5)
        let batch = try await FilteredPostsFlow(transport: forum).posts(in: Self.pizza, from: 1, criteria: Self.keepsNothing)
        // The forum serves page 5 for page 6 (R24): the topic ends after 5 pages. The pager says more, so the probe is needed.
        #expect((batch.endPage, batch.isFinished) == (5, true))
        let requests = await forum.requests
        #expect(requests.count == 6)
        #expect(requests[0].url.path == "/forum2.php")
        #expect(requests.dropFirst().map(\.url.path) == (2...6).map { "/hfr/Cuisine/pizza-maison-sujet_28563_\($0).htm" })
        #expect(requests.allSatisfy { $0.method == .get && $0.headers["Cookie"] == nil })
        // Six pages asked: 12 requests through `forum2.php` each, 7 with the served path.
        #expect(await forum.wireCount == 7)
    }

    @Test("A walk that starts past page 1 asks that first page by id, and the next ones at the served path")
    func startPage() async throws {
        let forum = WireCountingForum(html: try Capture.page("R20-topic-p1-anon"), maxPage: 4)
        _ = try await FilteredPostsFlow(transport: forum).posts(in: Self.pizza, from: 3, criteria: Self.keepsNothing)
        let paths = await forum.requests.map(\.url.path)
        #expect(paths == ["/forum2.php", "/hfr/Cuisine/pizza-maison-sujet_28563_4.htm", "/hfr/Cuisine/pizza-maison-sujet_28563_5.htm"])
    }

    /// R298e is captured for page 1 only: a stale slug at a later page is the same 301, not a capture.
    @Test("A stale slug is answered with the current one: the next request uses the current stem")
    func staleSlug() async throws {
        let forum = WireCountingForum(html: try Capture.page("R20-topic-p1-anon"), maxPage: 3, slugs: ["old-slug", "pizza-maison"])
        _ = try await FilteredPostsFlow(transport: forum).posts(in: Self.pizza, from: 1, criteria: Self.keepsNothing)
        let paths = await forum.requests.map(\.url.path)
        #expect(paths == [
            "/forum2.php", "/hfr/Cuisine/old-slug-sujet_28563_2.htm",
            "/hfr/Cuisine/pizza-maison-sujet_28563_3.htm", "/hfr/Cuisine/pizza-maison-sujet_28563_4.htm"
        ])
    }
}
