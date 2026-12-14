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
        try #require(shown, "no list with \(rows) rows")
        return try #require(found)
    }

    /// Waits until `reader` has shown its page in a web view on screen, then a moment for the first paint.
    func waitForReader(_ reader: TopicReaderModel?, in window: UIWindow) async throws {
        let reader = try #require(reader)
        let shown = await Self.wait(window, seconds: 90) {
            reader.page != nil && reader.hasShownDocument && Self.webView(in: window) != nil
        }
        try #require(shown, "the reader did not show its page")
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
        try #require(found, "no row « \(label) »; lists: \(seen)")
        let (list, path) = try #require(target)
        list.selectItem(at: path, animated: false, scrollPosition: [])
        list.delegate?.collectionView?(list, didSelectItemAt: path)
    }

    /// Scrolls the list that has the row labelled `label` until that row sits `top` points below the list's top edge; a row below
    /// the fold (Réglages' « Thème » section) is brought on screen a step at a time first, as `tapRow` does.
    func scroll(toRow label: String, top: CGFloat, in window: UIWindow) async throws {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        var tries = 0
        let done = await Self.wait(window) {
            tries += 1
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
                    let y = list.contentOffset.y + cell.frame.minY - list.bounds.minY - top
                    list.setContentOffset(CGPoint(x: 0, y: y), animated: false)
                    return true
                }
            }
            return false
        }
        try #require(done, "no row « \(label) » to scroll to")
        try await Task.sleep(for: .seconds(1.5))
        window.layoutIfNeeded()
    }

    /// Waits until something on screen has an accessibility label containing `text`.
    func waitForLabel(containing text: String, in window: UIWindow) async throws {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let shown = await Self.wait(window) {
            HostedAccessibility.elements(under: window).contains { $0.accessibilityLabel?.contains(text) == true }
        }
        try #require(shown, "no « \(text) » on screen")
    }

    /// Waits until a navigation bar on screen shows `title`.
    func waitForTitle(_ title: String, in window: UIWindow) async throws {
        HostedAccessibility.beginAutomation()
        defer { HostedAccessibility.endAutomation() }
        let shown = await Self.wait(window) {
            HostedAccessibility.elements(under: window).contains { $0.accessibilityLabel == title }
        }
        try #require(shown, "no « \(title) » on screen")
        try await Task.sleep(for: .seconds(1.5))
        window.layoutIfNeeded()
    }
}
