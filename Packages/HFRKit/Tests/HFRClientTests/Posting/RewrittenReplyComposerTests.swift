// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
import Testing
@testable import HFRClient

/// #1658: the rewritten answer link of a topic without a sub-category (`/hfr/apple/repondre-1711-513.htm`, `R1658a`) serves,
/// in place, the same reply composer as the `message.php` link (`R1658b`, user1, read-only GET; `R40a`, `R61b`).
@Suite("Composer behind a rewritten answer link")
struct RewrittenReplyComposerTests {
    @Test("R1658b: a reply form of topic 25/1711, page 513, with its token and pseudo")
    func loadsTheReplyForm() async throws {
        let url = try PostingCapture.pageURL("R1658b")
        #expect(url.absoluteString == "https://forum.hardware.fr/hfr/apple/repondre-1711-513.htm")
        let session = ScriptedPostingSession([try PostingCapture.form("R1658b")])
        let form = try await PostingFlow().loadForm(at: url, through: session)
        #expect(form.shape == .reply)
        #expect(form.form.action == "/bddpost.php?config=hfr.inc")
        #expect(form.pageURL == url)
        #expect(form.form.field(named: "cat")?.value == "25")
        #expect(form.form.field(named: "post")?.value == "1711")
        #expect(form.form.field(named: "subcat")?.value == "0")
        #expect(form.form.field(named: "page")?.value == "513")
        #expect(form.form.field(named: "hash_check")?.value.isEmpty == false)
        #expect(form.form.field(named: "pseudo")?.value == "user1")
        #expect(await session.requests.map(\.method) == [.get])
    }
}
