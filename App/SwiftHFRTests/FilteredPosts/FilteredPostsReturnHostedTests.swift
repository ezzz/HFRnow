import Foundation
import HFRClient
import HFRModels
import HFRNetwork
import HFRParsing
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit
import WebKit

/// #1701: going back from the reader « Voir dans le sujet non filtré » opened finds the filtered posts as they were left: the same
/// document, at the same place. The real reader in a navigation stack, as a collapsed split pushes it.
@MainActor
@Suite(.serialized)
struct FilteredPostsReturnHostedTests: ReaderWebTesting {
    /// Posts tall enough to scroll.
    private struct TallNormalizer: MessageContentNormalizing {
        func normalize(contentHTML: String, pageURL: URL) throws(ParsingError) -> MessageContent {
            MessageContent(html: "<div style=\"height:1500px\">texte</div>")
        }
    }

    private static func webView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        return view.subviews.lazy.compactMap { webView(in: $0) }.first
    }

    /// The token of the document `web` holds, read from the page once it is loaded; nil without an answer.
    private func token(in web: WKWebView) async -> String? {
        let script = "return document.readyState === 'complete' ? document.documentElement.dataset.token : null;"
        return try? await answer(of: "the filtered posts", within: WaitBudget.cap(.seconds(10))) {
            try await web.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: ReaderWebController.world)
        } as? String
    }

    @Test func goingBackFromTheTopicKeepsThePageAndItsPosition() async throws {
        let source = FakeFilteredSource { _, _, _ in filteredBatch(start: 1, end: 1) }
        let run = FilteredPostsModel(
            services: FilteredPostsServices(source: source, criteria: { FilteredPostsCriteria() }, normalizer: TallNormalizer())
        )
        let opened = OpenedFilters(run)
        run.start(topic: readerTopic, title: "Sujet", page: 1, after: nil)
        await run.settle()
        let model = filteredReader(try #require(opened.filters.last))
        let link = try #require(opened.result?.page.messages.last?.unfilteredLink)
        let target = try #require(ReaderTarget(link: link.url.absoluteString))
        let root = ThemedNavigationStack { TopicReaderView(model: model, services: filteredPostsReaderServices()) }
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        window.rootViewController = UIHostingController(rootView: root)
        window.isHidden = false
        defer { window.isHidden = true }
        #expect(await until { Self.webView(in: window) != nil })
        let web = try #require(Self.webView(in: window))
        #expect(await until(async: { await token(in: web) != nil }), "the filtered posts never loaded")
        let drawn = await token(in: web)
        // Tall enough to scroll, then 900 points down.
        #expect(await until { web.scrollView.contentSize.height > 2_500 })
        try await Task.sleep(for: .seconds(1)) // the first landing is over (`afterFirstFrames`)
        web.scrollView.contentOffset.y = 900
        #expect(await until { abs(web.scrollView.contentOffset.y - 900) < 1 })

        model.follow(target)
        #expect(model.linkedReader != nil)
        #expect(await until { web.window == nil }, "the reader never covered the filtered posts")
        model.closeLinkedReader()
        #expect(await until { web.window != nil }, "the filtered posts never came back")
        // A reload would come with the reappearance: leave it the time to run.
        try await Task.sleep(for: .seconds(2))
        #expect(Self.webView(in: window) === web)
        #expect(await token(in: web) == drawn, "the document was loaded again")
        #expect(abs(web.scrollView.contentOffset.y - 900) < 2, "at \(web.scrollView.contentOffset.y), left at 900")
    }
}
