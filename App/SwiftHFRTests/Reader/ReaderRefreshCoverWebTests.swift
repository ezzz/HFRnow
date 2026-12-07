import Darwin
import HFRModels
@testable import SwiftHFR
import Testing
import UIKit
import WebKit

/// #1421: a refresh replaces the document, and WebKit shows the new one at its top before the restore brings the reader back
/// (`WebKitResetWatch`, #995). The page on screen is kept, as a snapshot over the web view, until the new document stands where
/// the reader was. In the real web view, what the screen shows during the refresh is sampled at every offset change and every
/// display frame, with whether the cover hid it: no sample away from the reader's place may be uncovered. The cover's time limit
/// is set far above the tests' waits, so only the restore can take it away, except in the test of that limit.
@MainActor
@Suite(.serialized)
struct ReaderRefreshCoverWebTests: ReaderWebTesting {
    private let bars = UIEdgeInsets(top: 100, left: 0, bottom: 50, right: 0)
    /// Longer than any wait of this suite: a cover gone within it was taken away by the restore, not by the limit.
    private static let unreachedLimit: Duration = .seconds(600)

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
    static func covered(_ controller: ReaderWebController) -> Bool {
        controller.webView.subviews.contains { $0.accessibilityIdentifier == ReaderWebController.refreshCoverID && !$0.isHidden }
    }

    /// A ready document and where its page stands.
    private struct Shown {
        let controller: ReaderWebController
        let recorder: ReaderWebRecorder
        let start: Double
    }

    /// Document 1 shown and ready, at `scrollY` (nil: its end).
    private func pageAt(_ scrollY: Double?) async throws -> Shown {
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.obscuredInsets = bars
        controller.refreshCoverLimit = Self.unreachedLimit
        controller.show(tallDocument(token: 1, keepsScrollPosition: false))
        #expect(await until { recorder.ready == [1] })
        #expect(await settled(controller))
        #expect(await showsDocument(controller))
        let end = (try await evaluate(
            "return document.documentElement.scrollHeight - window.innerHeight;", in: controller
        ) as? NSNumber)?.doubleValue ?? 0
        let start = scrollY ?? end
        #expect(await scrollPage(toScrollY: start, in: controller), "the page never reached \(start)")
        return Shown(controller: controller, recorder: recorder, start: start)
    }

    /// Document 1 at `scrollY` (nil: its end), then document 2 shown with `keepsScrollPosition`; returns where document 1 was
    /// and what the screen showed from the show until document 2 stood at its place uncovered.
    private func refresh(
        from scrollY: Double?, keepsScrollPosition: Bool = true
    ) async throws -> (start: Double, frames: [RefreshFrames.Sample]) {
        let shown = try await pageAt(scrollY)
        let (controller, recorder, start) = (shown.controller, shown.recorder, shown.start)
        let frames = RefreshFrames(of: controller)
        defer { frames.stop() }
        controller.show(tallDocument(token: 2, keepsScrollPosition: keepsScrollPosition))
        let target = keepsScrollPosition ? start : 0
        let landed = await until(async: {
            guard recorder.ready == [1, 2], !Self.covered(controller), abs(Double(controller.readingTop) - target) <= 1,
                  let page = (try? await self.evaluate("return window.scrollY;", in: controller)) as? NSNumber else { return false }
            return abs(page.doubleValue - target) <= 1
        }, timeout: .seconds(60))
        let state = "\(await scrollState(of: controller)), ready \(recorder.ready)"
        #expect(landed, "never landed at \(target) uncovered: \(state); \(RefreshFrames.trace(frames.list)); moves: \(frames.movesTrace)")
        return (start, frames.list)
    }

    /// Document 1 at 2000, then its refresh shown: covered, not ready yet.
    private func coveredRefresh() async throws -> (ReaderWebController, ReaderWebRecorder) {
        let shown = try await pageAt(2000)
        let (controller, recorder) = (shown.controller, shown.recorder)
        controller.show(tallDocument(token: 2, keepsScrollPosition: true))
        #expect(Self.covered(controller))
        return (controller, recorder)
    }

    /// #1617: under Noël abusé the page and the web view are transparent over the screen's backdrop; the cover stays opaque (the
    /// theme's background), or the new document's top would show through the snapshot.
    @Test func theCoverIsOpaqueOverNoelAbusesTransparentPage() async throws {
        let shown = try await pageAt(2000)
        let controller = shown.controller
        controller.theme = ReaderNoelBackdropTests.noelAbuse
        controller.show(tallDocument(token: 2, keepsScrollPosition: true))
        let cover = try #require(controller.webView.subviews.first { $0.accessibilityIdentifier == ReaderWebController.refreshCoverID })
        var alpha: CGFloat = 0
        cover.backgroundColor?.getRed(nil, green: nil, blue: nil, alpha: &alpha)
        #expect(alpha == 1)
    }

    /// The operator's case: a refresh pulled from the page's end never shows the top of the new document, not even when the
    /// cover goes (Fable on #1486: the scroll view shows the page's scroll one commit after the page answers).
    @Test func aRefreshFromThePagesEndNeverShowsItsTop() async throws {
        let (start, frames) = try await refresh(from: nil)
        #expect(start > 2000, "the page's end: \(start)")
        let shown = frames.filter { !$0.covered && abs($0.top - start) > 1 }
        #expect(shown.isEmpty, "uncovered samples away from \(start) (c: covered): \(RefreshFrames.trace(frames))")
        #expect(frames.contains { $0.covered }, "the reset never came under the cover: \(RefreshFrames.trace(frames))")
    }

    @Test func aRefreshFromMidPageNeverShowsItsTop() async throws {
        let (start, frames) = try await refresh(from: 2000)
        let shown = frames.filter { !$0.covered && abs($0.top - start) > 1 }
        #expect(shown.isEmpty, "uncovered samples away from \(start) (c: covered): \(RefreshFrames.trace(frames))")
    }

    /// At the top there is nothing to hide: no cover, and the page stays at its top.
    @Test func aRefreshFromTheTopIsNeverCovered() async throws {
        let frames = try await refresh(from: 0).frames
        #expect(!frames.contains { $0.covered }, "covered: \(RefreshFrames.trace(frames))")
    }

    /// Another page (no position kept) opens at its top, as before: the cover is for a refresh only.
    @Test func aPageChangeIsNeverCovered() async throws {
        let frames = try await refresh(from: 2000, keepsScrollPosition: false).frames
        #expect(!frames.contains { $0.covered }, "covered: \(RefreshFrames.trace(frames))")
    }

    /// The page answers its `scrollY` once the restore scrolled, and null when the member touched it first: the app uncovers
    /// on either answer.
    @Test func theRestoreAnswersItsScrollYOrNullWhenTouchedFirst() async throws {
        let controller = try await pageAt(0).controller
        let scrolled = try await evaluate("return await window.hfrReader.restoreScroll(1000, null);", in: controller) as? NSNumber
        #expect(scrolled?.doubleValue == 1000, "answer: \(String(describing: scrolled))")
        let touched = try await evaluate("""
            const answer = window.hfrReader.restoreScroll(500, null);
            window.dispatchEvent(new Event('touchstart'));
            return await answer;
            """, in: controller)
        #expect(touched == nil || touched is NSNull, "answer: \(String(describing: touched))")
    }

    /// Only the limit can take away a cover whose restore never answers (no document 99 is ever shown): the page shows anyway.
    @Test func aCoverWhoseRestoreNeverAnswersGoesAtTheLimit() async throws {
        let controller = try await pageAt(2000).controller
        controller.refreshCoverLimit = .milliseconds(300)
        controller.coverForRefresh(token: 99)
        #expect(Self.covered(controller))
        #expect(await until({ !Self.covered(controller) }, timeout: .seconds(30)), "the cover outlived its limit")
    }

    /// A null answer (the member took the page first) uncovers at once; an answer for another document changes nothing.
    @Test func aNullAnswerRemovesTheCover() async throws {
        let (controller, _) = try await coveredRefresh()
        controller.refreshRestored(token: 1, scrollY: nil)
        #expect(Self.covered(controller), "another document's answer took the cover away")
        controller.refreshRestored(token: 2, scrollY: nil)
        #expect(!Self.covered(controller))
    }

    /// The page's answer is not enough: the cover stays until the scroll view shows the answered `scrollY` too (Fable on
    /// #1486: the page's scroll can reach the scroll view a commit after the answer). One main-actor turn, before document 2
    /// is ready: the scroll view still shows document 1 at 2000 when the answer says 3000.
    @Test func theCoverWaitsForTheScrollViewToShowTheAnsweredPlace() async throws {
        let (controller, _) = try await coveredRefresh()
        let scrollView = controller.webView.scrollView
        controller.refreshRestored(token: 2, scrollY: 3000)
        #expect(Self.covered(controller), "uncovered at the answer, the scroll view at \(controller.readingTop)")
        scrollView.contentOffset = CGPoint(x: 0, y: 3000 - bars.top)
        #expect(!Self.covered(controller), "still covered with the scroll view at \(controller.readingTop)")
    }

    /// A refresh cut by the screen going away takes its cover with it: a reader that comes back never finds a frozen page.
    @Test func aStopRemovesTheCover() async throws {
        let (controller, _) = try await coveredRefresh()
        controller.stopLoading()
        #expect(!Self.covered(controller))
    }

    /// A refresh that fails (its content process dies twice before it is ready) is reported uncovered.
    @Test func aReportedFailureRemovesTheCover() async throws {
        let (controller, recorder) = try await coveredRefresh()
        controller.webViewWebContentProcessDidTerminate(controller.webView)
        #expect(Self.covered(controller), "the reload after the first death is still the refresh")
        controller.webViewWebContentProcessDidTerminate(controller.webView)
        #expect(recorder.failed == [2])
        #expect(!Self.covered(controller))
    }

    /// Another document shown during a covered refresh takes the cover away, and gets none: what is on screen is not ready.
    @Test func aSecondShowDuringACoveredRefreshIsNotCovered() async throws {
        let (controller, recorder) = try await coveredRefresh()
        controller.show(tallDocument(token: 3, keepsScrollPosition: true))
        #expect(!Self.covered(controller))
        #expect(await until { recorder.ready.contains(3) })
        #expect(!Self.covered(controller))
    }
}

/// What the screen shows during a refresh: the scroll view's reading top and whether the cover hid it, at every offset change
/// and every display frame (the cover going changes no offset), a sample only when it differs from the last one.
@MainActor
final class RefreshFrames: NSObject {
    struct Sample: Equatable {
        let top: Double
        let covered: Bool
    }

    private(set) var list: [Sample] = []
    /// Who moved the scroll view (#1567): each change of its reading top, with the first WebKit, UIKit or app frame that set it
    /// and the display frame it came in (two moves in one frame: one commit). The first `maximumMoves` only.
    private(set) var moves: [String] = []
    private static let maximumMoves = 40
    private var lastMovedTop: Int?
    private var frames = 0
    private weak var controller: ReaderWebController?
    private var observation: NSKeyValueObservation?
    private var link: CADisplayLink?

    init(of controller: ReaderWebController) {
        self.controller = controller
        super.init()
        observation = controller.webView.scrollView.observe(\.contentOffset, options: [.new]) { [weak self] _, _ in
            // Return addresses only: symbols are looked up for the moves kept, not at every offset change.
            let addresses = Thread.callStackReturnAddresses
            MainActor.assumeIsolated {
                self?.sample()
                self?.moved(from: addresses)
            }
        }
        let link = CADisplayLink(target: self, selector: #selector(frame))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func frame() {
        frames += 1
        sample()
    }

    private func moved(from addresses: [NSNumber]) {
        guard let controller, moves.count < Self.maximumMoves else { return }
        let top = Int(Double(controller.readingTop).rounded())
        guard top != lastMovedTop else { return }
        lastMovedTop = top
        moves.append("\(top) f\(frames) \(Self.caller(addresses))")
    }

    /// The symbol of the first return address in WebKit, UIKit or the app: what set the offset, past the observation's own
    /// frames (the tests, Foundation's KVO).
    private static func caller(_ addresses: [NSNumber]) -> String {
        let modules: Set = ["WebKit", "UIKitCore", "SwiftHFR"]
        for address in addresses {
            var info = Dl_info()
            guard dladdr(UnsafeRawPointer(bitPattern: address.uintValue), &info) != 0, let path = info.dli_fname,
                  modules.contains(URL(fileURLWithPath: String(cString: path)).lastPathComponent) else { continue }
            return info.dli_sname.map { String(String(cString: $0).prefix(90)) } ?? "?"
        }
        return "?"
    }

    private func sample() {
        guard let controller else { return }
        let now = Sample(top: Double(controller.readingTop), covered: ReaderRefreshCoverWebTests.covered(controller))
        if list.last != now { list.append(now) }
    }

    func stop() {
        observation?.invalidate()
        link?.invalidate()
    }

    /// `moves` for a failure message.
    var movesTrace: String {
        moves.joined(separator: "; ")
    }

    static func trace(_ samples: [Sample]) -> String {
        samples.map { "\(Int($0.top.rounded()))\($0.covered ? "c" : "")" }.joined(separator: " ")
    }
}
