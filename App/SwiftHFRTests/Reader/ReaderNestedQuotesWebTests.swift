import Foundation
import HFRModels
@testable import SwiftHFR
import Testing
import UIKit

/// #1739: the two BBCode nesting test messages of a real page (`R1739a`: the four quote kinds nested up to five deep, with code,
/// fixed and spoiler blocks at every level) go through the live parse and the reader without a failure, keep every quote table,
/// and every quote header the reader shows is laid out and readable (WCAG AA), in light and dark.
@MainActor
@Suite(.serialized)
struct ReaderNestedQuotesWebTests: ReaderWebTesting {
    static let pageURL = "https://forum.hardware.fr/hfr/Programmation/Divers-6/topic-outil-sauvegardez-sujet_44688_193.htm"

    static func page() throws -> ReaderPage {
        let data = try LiveTopicPageSourceTests.capture("R1739a-topic-page-bbcode-nesting-tests.html")
        let html = try #require(String(data: data, encoding: .utf8))
        return try LiveTopicPageSource.parse(html, pageURL: try #require(URL(string: pageURL)), normalizer: LiveContentNormalizer())
    }

    /// Per message: [quote tables, headers outside a closed spoiler, those laid out, the lowest contrast among them].
    static func probe(post: Int) -> String {
        """
        \(ContrastProbe.helpers)
        const article = document.querySelector('article[data-post="\(post)"]');
        if (!article) { return JSON.stringify([-1, -1, -1, -1]); }
        const kinds = ['citation', 'oldcitation', 'quote'];
        const isQuote = (t) => kinds.some((k) => t.classList.contains(k));
        const tables = [...article.querySelectorAll('table')].filter(isQuote);
        const headers = [...article.querySelectorAll('b.s1')]
            .filter((b) => { const t = b.closest('table'); return t && isQuote(t); })
            .filter((b) => !b.closest('.masque'));
        const shown = headers.filter((b) => { const r = b.getBoundingClientRect(); return r.width > 0 && r.height > 0; });
        const lowest = shown.reduce((m, b) => Math.min(m, ratio(b)), 99);
        return JSON.stringify([tables.length, headers.length, shown.length, lowest]);
        """
    }

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func nestedQuoteHeadersAreShownAndReadable(style: UIUserInterfaceStyle) async throws {
        let page = try Self.page()
        let posts = [2_489_338, 2_494_690]
        #expect(posts.allSatisfy { post in page.messages.contains { $0.numreponse == post } })
        let (controller, recorder) = makeController(transport: imageTransport())
        recorder.window?.overrideUserInterfaceStyle = style
        let token = style == .dark ? 2 : 1
        controller.show(ReaderDocument(
            token: token, html: TopicHTMLBuilder.document(for: page, token: token), anchor: nil, keepsScrollPosition: false
        ))
        #expect(await until { recorder.ready == [token] }, "ready: \(recorder.ready)")
        #expect(recorder.failed.isEmpty)
        for post in posts {
            let json = try await evaluate(Self.probe(post: post), in: controller) as? String ?? ""
            let seen = try JSONDecoder().decode([Double].self, from: Data(json.utf8))
            try #require(seen.count == 4, "\(post)")
            // 12 + 12 + 24 and 24 + 12 + 12 quote tables in the capture (`BBCodeNestingCaptureTests`): none dropped.
            #expect(seen[0] == 48, "\(post): quote tables")
            // One header per quote table, none inside a spoiler (counted on the capture's raw tags): all 48 shown.
            #expect(seen[1] == 48, "\(post): quote headers \(seen[1])")
            #expect(seen[2] == 48, "\(post): headers laid out \(seen[2])")
            #expect(seen[3] >= 4.5, "\(post), \(style.rawValue): lowest header contrast \(seen[3])")
        }
    }
}
