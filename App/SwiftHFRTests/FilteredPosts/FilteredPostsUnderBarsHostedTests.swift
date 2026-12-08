import Foundation
import HFRClient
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
/// stack as its sheet builds it: the page runs under the bars and its insets end at them, as `ReaderDockedComposerInsetsHostedTests`
/// pins the reader's. Without the hosting the web view sits between the bars with no inset: it does not run under them and the bar's
/// height is not counted.
@MainActor
@Suite(.serialized)
struct FilteredPostsUnderBarsHostedTests {
    private struct PassNormalizer: MessageContentNormalizing {
        func normalize(contentHTML: String, pageURL: URL) throws(ParsingError) -> MessageContent {
            MessageContent(html: contentHTML)
        }
    }

    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone))
    func theResultPageRunsUnderTheBarsAndItsInsetsEndAtThem() async throws {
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
        // Polls until the page has its insets and they stop moving (the bar's hint and the title's subtitle land in later passes,
        // #1194): four equal reads in a row; a timeout ends red below.
        var last: [CGFloat] = []
        var steady = 0
        let settled = await until(every: .milliseconds(50)) {
            window.layoutIfNeeded()
            guard let webView = Self.find(WKWebView.self, in: window) else { return false }
            let insets = webView.scrollView.contentInset
            let now = [insets.top, insets.bottom, webView.convert(webView.bounds, to: window).minY]
            steady = insets.top > 0 && insets.bottom > 0 && now == last ? steady + 1 : 0
            last = now
            return steady >= 4
        }
        try #require(settled, "the page never got insets: \(last)")
        let webView = try #require(Self.find(WKWebView.self, in: window))
        let bar = try #require(Self.find(UINavigationBar.self, in: window))
        let navigationBottom = bar.convert(bar.bounds, to: window).maxY
        let insets = webView.scrollView.contentInset
        let webFrame = webView.convert(webView.bounds, to: window)
        // The page runs under the bars (the reader's rule, HIG: extend content under the bars): its frame is the whole window, and
        // the insets, not the frame, keep the first header below the navigation bar. Without `ReaderUnderBars` the web view sits
        // between the bars with no inset.
        #expect(webFrame.minY < navigationBottom, "page \(webFrame) starts below the navigation bar \(navigationBottom)")
        #expect(abs(webFrame.maxY - window.bounds.maxY) < 1, "page \(webFrame) ends above the window \(window.bounds)")
        #expect(abs(webFrame.minY + insets.top - navigationBottom) < 1, "top inset \(insets.top), navigation bar \(navigationBottom)")
        // The bottom inset ends at the next-batch bar: not under it, and not a bar's height above it (counted twice, or a keyboard).
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        // SwiftUI builds its accessibility nodes once the tree is on: wait for the bar's button, as the docked test does.
        let nextBatch = { HostedAccessibility.elements(under: window).first { $0.accessibilityLabel == "Résultats suivants" } }
        try #require(await until { nextBatch() != nil }, "no « Résultats suivants » in the window")
        let button = try #require(nextBatch())
        let pageEnd = webFrame.maxY - insets.bottom
        #expect(pageEnd <= button.accessibilityFrame.minY + 0.5, "page ends at \(pageEnd), bar's button \(button.accessibilityFrame)")
        #expect(pageEnd >= button.accessibilityFrame.minY - 40, "page ends at \(pageEnd), bar's button \(button.accessibilityFrame)")
    }

    private static func find<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
        if let found = view as? T { return found }
        return view.subviews.lazy.compactMap { find(type, in: $0) }.first
    }
}
