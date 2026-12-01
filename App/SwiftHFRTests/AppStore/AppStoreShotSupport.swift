import HFRModels
@testable import SwiftHFR
import SwiftUI
import Testing
import UIKit
import WebKit

/// #1606: the steps the screenshot tests share, on a window of the real root.
@MainActor
extension AppStoreRig {
    /// Waits for a list under `window` with at least `rows` rows; returns it.
    func waitForRows(_ rows: Int, in window: UIWindow) async throws -> UICollectionView {
        var found: UICollectionView?
        let shown = await Self.wait(window) {
            found = Self.lists(in: window).max { $0.visibleCells.count < $1.visibleCells.count }
            return (found?.visibleCells.count ?? 0) >= rows
        }
        #expect(shown, "no list with \(rows) rows")
        return try #require(found)
    }

    /// Waits until `reader` has shown its page in a web view on screen, then a moment for the first paint.
    func waitForReader(_ reader: TopicReaderModel?, in window: UIWindow) async throws {
        let reader = try #require(reader)
        let shown = await Self.wait(window, seconds: 90) {
            reader.page != nil && reader.hasShownDocument && Self.webView(in: window) != nil
        }
        #expect(shown, "the reader did not show its page")
        try await Task.sleep(for: .seconds(2.5))
        window.layoutIfNeeded()
    }

    /// The web view of the reader on screen.
    static func webView(in view: UIView) -> WKWebView? {
        if let web = view as? WKWebView { return web }
        return view.subviews.lazy.compactMap { webView(in: $0) }.first
    }

    /// Opens the row whose text contains `label` in the first list that has one, as a tap does (SwiftUI's list writes its
    /// selection from the collection view's delegate).
    func tapRow(_ label: String, in window: UIWindow) async throws {
        var target: (UICollectionView, IndexPath)?
        // SwiftUI builds its accessibility tree (the rows' labels) only for an assistive technology: switched on for the lookup.
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        var tries = 0
        let found = await Self.wait(window) {
            tries += 1
            // A long form (Réglages): the row may sit below the fold, so the lists scroll down a step at a time.
            if tries > 10, tries.isMultiple(of: 5) {
                for list in Self.lists(in: window) {
                    let end = list.contentSize.height - list.bounds.height + list.adjustedContentInset.bottom
                    let step = list.contentOffset.y + list.bounds.height / 2
                    list.setContentOffset(CGPoint(x: 0, y: min(step, max(end, 0))), animated: false)
                }
            }
            for list in Self.lists(in: window) {
                for cell in list.visibleCells where HostedAccessibility.elements(under: cell).contains(where: {
                    $0.accessibilityLabel?.hasPrefix(label) == true
                }) {
                    if let path = list.indexPath(for: cell) {
                        target = (list, path)
                        return true
                    }
                }
            }
            return false
        }
        let seen = Self.lists(in: window).map { list in
            list.visibleCells.map { HostedAccessibility.elements(under: $0).compactMap(\.accessibilityLabel) }
        }
        #expect(found, "no row « \(label) »; lists: \(seen)")
        let (list, path) = try #require(target)
        list.selectItem(at: path, animated: false, scrollPosition: [])
        list.delegate?.collectionView?(list, didSelectItemAt: path)
    }

    /// Asks the split on screen for two columns, the sidebar hidden (honoured from 820 pt; at 760 pt SwiftUI keeps the overlay).
    static func hideSidebar(in window: UIWindow) {
        var queue: [UIViewController] = window.rootViewController.map { [$0] } ?? []
        while !queue.isEmpty {
            let controller = queue.removeFirst()
            if let split = controller as? UISplitViewController, split.viewIfLoaded?.window != nil {
                split.preferredSplitBehavior = .tile
                split.preferredDisplayMode = .oneBesideSecondary
                split.hide(.primary)
                split.show(.supplementary)
                return
            }
            queue.append(contentsOf: controller.children)
        }
    }

    /// Waits until a navigation bar on screen shows `title`.
    func waitForTitle(_ title: String, in window: UIWindow) async {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let shown = await Self.wait(window) {
            HostedAccessibility.elements(under: window).contains { $0.accessibilityLabel == title }
        }
        #expect(shown, "no « \(title) » on screen")
        try? await Task.sleep(for: .seconds(1.5))
        window.layoutIfNeeded()
    }
}
