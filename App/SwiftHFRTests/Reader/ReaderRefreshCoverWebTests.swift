import HFRModels
@testable import SwiftHFR
import Testing
import UIKit
import WebKit

/// #1421: a refresh replaces the document, and WebKit shows the new one at its top before the restore brings the reader back
/// (`WebKitResetWatch`, #995). The page on screen is kept, as a snapshot over the web view, until the new document stands where
/// the reader was. In the real web view, every offset the scroll view takes during the refresh is recorded with whether the
/// cover hid it: no offset away from the reader's place may be uncovered.
@MainActor
@Suite(.serialized)
struct ReaderRefreshCoverWebTests: ReaderWebTesting {
    private let bars = UIEdgeInsets(top: 100, left: 0, bottom: 50, right: 0)

    private func tallDocument(token: Int, keepsScrollPosition: Bool) -> ReaderDocument {
        func message(_ number: Int) -> ReaderMessage {
            ReaderMessage(
                numreponse: number, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "", editNote: nil, quotedByCount: nil,
                content: MessageContent(html: "<div style=\"height:1500px\">m\(number)</div>")
            )
        }
        let page = ReaderPage(
            topicID: readerTopic, title: "T", currentPage: 1, maxPage: 1, messages: [message(1), message(2), message(3)]
        )
        return ReaderDocument(
            token: token, html: TopicHTMLBuilder.document(for: page, token: token), anchor: nil,
            keepsScrollPosition: keepsScrollPosition
        )
    }

    /// Whether the refresh cover hides the web view's page (a test reads the view tree, not the controller's state).
    private static func covered(_ controller: ReaderWebController) -> Bool {
        controller.webView.subviews.contains { $0.accessibilityIdentifier == ReaderWebController.refreshCoverID && !$0.isHidden }
    }

    /// Document 1 at `scrollY` (nil: its end), then document 2 shown with `keepsScrollPosition`; returns where document 1 was,
    /// every offset of the scroll view after the show as `(reading top, covered)`.
    private func refresh(
        from scrollY: Double?, keepsScrollPosition: Bool = true
    ) async throws -> (start: Double, frames: [(top: Double, covered: Bool)]) {
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.obscuredInsets = bars
        controller.show(tallDocument(token: 1, keepsScrollPosition: false))
        #expect(await until { recorder.ready == [1] })
        #expect(await settled(controller))
        #expect(await showsDocument(controller))
        let end = (try await evaluate(
            "return document.documentElement.scrollHeight - window.innerHeight;", in: controller
        ) as? NSNumber)?.doubleValue ?? 0
        let start = scrollY ?? end
        #expect(await scrollPage(toScrollY: start, in: controller), "the page never reached \(start)")
        let frames = Frames(of: controller)
        defer { frames.stop() }
        controller.show(tallDocument(token: 2, keepsScrollPosition: keepsScrollPosition))
        let target = keepsScrollPosition ? start : 0
        let landed = await until(async: {
            guard recorder.ready == [1, 2], !Self.covered(controller), abs(Double(controller.readingTop) - target) <= 1,
                  let page = (try? await self.evaluate("return window.scrollY;", in: controller)) as? NSNumber else { return false }
            return abs(page.doubleValue - target) <= 1
        }, timeout: .seconds(120))
        let state = await scrollState(of: controller)
        #expect(landed, "never landed at \(target) uncovered: \(state)")
        return (start, frames.list)
    }

    /// Every offset the scroll view takes, as its reading top and whether the cover hid it then.
    @MainActor
    private final class Frames {
        private(set) var list: [(top: Double, covered: Bool)] = []
        private var observation: NSKeyValueObservation?

        init(of controller: ReaderWebController) {
            observation = controller.webView.scrollView.observe(\.contentOffset, options: [.new]) { [weak self, weak controller] _, _ in
                MainActor.assumeIsolated {
                    guard let self, let controller else { return }
                    self.list.append((Double(controller.readingTop), ReaderRefreshCoverWebTests.covered(controller)))
                }
            }
        }

        func stop() {
            observation?.invalidate()
        }
    }

    private static func trace(_ frames: [(top: Double, covered: Bool)]) -> String {
        frames.map { "\(Int($0.top.rounded()))\($0.covered ? "c" : "")" }.joined(separator: " ")
    }

    /// The operator's case: a refresh pulled from the page's end never shows the top of the new document.
    @Test func aRefreshFromThePagesEndNeverShowsItsTop() async throws {
        let (start, frames) = try await refresh(from: nil)
        #expect(start > 2000, "the page's end: \(start)")
        let shown = frames.filter { !$0.covered && abs($0.top - start) > 1 }
        #expect(shown.isEmpty, "uncovered offsets away from \(start) (c: covered): \(Self.trace(frames))")
        #expect(frames.contains { $0.covered }, "the reset never came under the cover: \(Self.trace(frames))")
    }

    @Test func aRefreshFromMidPageNeverShowsItsTop() async throws {
        let (start, frames) = try await refresh(from: 2000)
        let shown = frames.filter { !$0.covered && abs($0.top - start) > 1 }
        #expect(shown.isEmpty, "uncovered offsets away from \(start) (c: covered): \(Self.trace(frames))")
    }

    /// At the top there is nothing to hide: no cover, and the page stays at its top.
    @Test func aRefreshFromTheTopIsNeverCovered() async throws {
        let frames = try await refresh(from: 0).frames
        #expect(!frames.contains { $0.covered }, "covered: \(Self.trace(frames))")
    }

    /// Another page (no position kept) opens at its top, as before: the cover is for a refresh only.
    @Test func aPageChangeIsNeverCovered() async throws {
        let frames = try await refresh(from: 2000, keepsScrollPosition: false).frames
        #expect(!frames.contains { $0.covered }, "covered: \(Self.trace(frames))")
    }

    /// A refresh cut by the screen going away takes its cover with it: a reader that comes back never finds a frozen page.
    @Test func aStopRemovesTheCover() async throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.obscuredInsets = bars
        controller.show(tallDocument(token: 1, keepsScrollPosition: false))
        #expect(await until { recorder.ready == [1] })
        #expect(await showsDocument(controller))
        #expect(await scrollPage(toScrollY: 2000, in: controller))
        controller.show(tallDocument(token: 2, keepsScrollPosition: true))
        #expect(Self.covered(controller))
        controller.stopLoading()
        #expect(!Self.covered(controller))
    }
}
