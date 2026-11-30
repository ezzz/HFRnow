@testable import SwiftHFR
import Testing
import UIKit
import WebKit

/// Operator's device check of #1574 (head 331b7292, iPhone Duo inner screen in portrait, Messages): opening the docked reply
/// composer brought the list column to the front, over the reader, dimmed and no longer scrollable. The keyboard did it: the roots
/// read their orientation from their own frame, which ends at the keyboard; on the inner screen in portrait (1004 × 1427 pt) the
/// keyboard left it wider than tall, so the split took it for landscape and showed the list (`DuoSplitColumns`).
///
/// The simulator's keyboard is the cover screen's (about 300 pt), too short to cross that line on a 1004 × 1427 window, so the
/// window here is a portrait split window that a real keyboard does cross (600 × 800, regular, its bottom on the screen's
/// bottom, where the keyboard rises); landscape (800 × 500) checks nothing moves either.
@MainActor
@Suite(.serialized)
struct ReaderDuoKeyboardColumnsHostedTests: ReaderWebTesting {
    @Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone), arguments: [true, false], DuoComposerHost.Tab.allCases)
    func theColumnsStayAsTheyWereWhenTheKeyboardRises(portrait: Bool, tab: DuoComposerHost.Tab) async throws {
        let hosted = try await DuoComposerHost.open(layout: portrait ? .innerPortrait : .innerLandscape, tab: tab)
        let window = hosted.window
        defer {
            window.endEditing(true)
            window.isHidden = true
        }
        let screen = window.screen.bounds
        let size = portrait ? CGSize(width: 600, height: 800) : CGSize(width: 800, height: 500)
        window.frame = CGRect(origin: CGPoint(x: 0, y: screen.maxY - size.height), size: size)
        window.makeKeyAndVisible()
        let split = try #require(DuoComposerHost.split(in: window))
        let before = await Self.steadyColumns(split, in: window)
        await hosted.reader.requestReply()
        _ = try await hosted.settledCard()
        // The editor takes the keyboard, as a tap in it does on a device.
        let editor = Self.views(in: window).compactMap { $0 as? UITextView }.first { $0.isEditable && $0.window != nil }
        editor?.becomeFirstResponder()
        let raised = await until({ window.layoutIfNeeded(); return Self.keyboardHeight(window) > 150 }, timeout: .seconds(15))
        let after = await Self.steadyColumns(split, in: window)
        let page = Self.pageTakesTouches(window)
        let what = "\(portrait ? "portrait" : "landscape") \(tab)"
        print("[1568] keyboard \(what): keyboard \(Self.keyboardHeight(window)), columns \(before) -> \(after), page \(page)")
        try #require(raised, "the software keyboard never rose (editor \(editor != nil), \(Self.keyboardHeight(window)) pt)")
        #expect(after == before, "\(what): the keyboard changed the split's columns: \(before) -> \(after)")
        #expect(page, "\(what): a touch on the page above the bar does not reach the page")
        #expect(DuoComposerHost.presented(in: window).isEmpty)
    }
}

extension ReaderDuoKeyboardColumnsHostedTests {
    /// The split's columns once they hold still for half a second.
    private static func steadyColumns(_ split: UISplitViewController, in window: UIWindow) async -> String {
        var last = ""
        var steady = 0
        await SwiftHFRTests.until(every: .milliseconds(50), timeout: .seconds(10)) {
            window.layoutIfNeeded()
            let now = DuoComposerHost.columns(split)
            steady = now == last ? steady + 1 : 0
            last = now
            return steady >= 10
        }
        return last
    }

    /// The keyboard's height over the window, as its layout guide has it.
    private static func keyboardHeight(_ window: UIWindow) -> CGFloat {
        window.rootViewController?.view.keyboardLayoutGuide.layoutFrame.height ?? 0
    }

    /// Whether a touch in the middle of the page's visible band (between the bars and the docked composer, the web view's obscured
    /// insets) lands in the page, not in a dimming view or a column over it.
    private static func pageTakesTouches(_ window: UIWindow) -> Bool {
        guard let web = views(in: window).compactMap({ $0 as? WKWebView }).first(where: { $0.window != nil }) else { return false }
        let frame = web.convert(web.bounds, to: window)
        let insets = web.obscuredContentInsets
        let point = CGPoint(x: frame.midX, y: frame.minY + insets.top + (frame.height - insets.top - insets.bottom) / 2)
        guard let hit = window.hitTest(point, with: nil) else { return false }
        return sequence(first: hit, next: \.superview).contains { $0 === web }
    }

    private static func views(in view: UIView) -> [UIView] { DuoComposerHost.views(in: view) }
}
