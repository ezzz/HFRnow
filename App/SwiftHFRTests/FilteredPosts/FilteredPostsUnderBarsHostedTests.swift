import HFRModels
import HFRNetwork
import HFRParsing
import HFRStorage
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit
import WebKit

/// #1534 (the #641 / #852 class): the filtered-posts page hosts the reader's web view through `ReaderUnderBars`, so the banner
/// of the top and the « Résultats suivants » bar of the bottom are counted in the page's insets. The real view, in a navigation
/// stack as its sheet builds it: the page is the space between the two bars, as `ReaderDockedComposerInsetsHostedTests` pins the
/// reader's. Without the hosting the web view's insets stay zero and the first post's header sits under the navigation bar.
@MainActor
@Suite(.serialized)
struct FilteredPostsUnderBarsHostedTests {
    private struct PassNormalizer: MessageContentNormalizing {
        func normalize(contentHTML: String, pageURL: URL) throws(ParsingError) -> MessageContent {
            MessageContent(html: contentHTML)
        }
    }

    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone))
    func theResultPageIsLaidBetweenTheNavigationBarAndTheNextBatchBar() async throws {
        let source = FakeFilteredSource { _, _, _ in filteredBatch(start: 1, end: 1) }
        let model = FilteredPostsModel(
            services: FilteredPostsServices(source: source, criteria: { FilteredPostsCriteria() }, normalizer: PassNormalizer())
        )
        model.start(topic: readerTopic, title: "Sujet", page: 1, after: nil)
        await model.settle()
        #expect(model.result != nil)
        let services = ReaderServices(
            imageFetcher: ReaderImageFetcher(transport: MockTransport(replies: [])),
            settings: .live(store: InMemorySettingsStore(), isOnWiFi: { true }, pseudo: nil, pseudoLists: { PseudoLists() }),
            profiles: FakeUserProfiles([])
        )
        let host = UIHostingController(rootView: ThemedNavigationStack { FilteredPostsView(model: model, services: services) })
        let scene = try #require(UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.effectiveGeometry.coordinateSpace.bounds
        window.rootViewController = host
        window.isHidden = false
        defer { window.isHidden = true }
        host.view.layoutIfNeeded()
        // Polls until the web view has its insets (a timeout ends red below).
        _ = await until {
            window.layoutIfNeeded()
            guard let webView = Self.find(WKWebView.self, in: window) else { return false }
            return webView.scrollView.contentInset.top > 0 && webView.scrollView.contentInset.bottom > 0
        }
        let webView = try #require(Self.find(WKWebView.self, in: window))
        let bar = try #require(Self.find(UINavigationBar.self, in: window))
        let navigationBottom = bar.convert(bar.bounds, to: window).maxY
        let insets = webView.scrollView.contentInset
        let webFrame = webView.convert(webView.bounds, to: window)
        #expect(abs(webFrame.minY + insets.top - navigationBottom) < 1, "top inset \(insets.top), navigation bar \(navigationBottom)")
        // The next-batch bar is a real bar: its button and hint at least a button's height.
        #expect(insets.bottom >= 44, "bottom inset \(insets.bottom)")
    }

    private static func find<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
        if let found = view as? T { return found }
        return view.subviews.lazy.compactMap { find(type, in: $0) }.first
    }
}
