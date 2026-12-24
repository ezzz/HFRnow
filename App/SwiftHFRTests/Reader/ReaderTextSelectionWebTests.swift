import Foundation
import HFRModels
@testable import SwiftHFR
import Testing
import WebKit

/// Issue #534 in the real web view: `reader.js` tells the app whether a text of the page is selected (legacy
/// `textInteractionTrackingScript`, `MessagesView.swift:1050-1097` @ 87fe0d1c), so the page swipe leaves the drag to the selection.
@MainActor
@Suite(.serialized)
struct ReaderTextSelectionWebTests: ReaderWebTesting {
    private let content = "<p id=\"text\">un texte à choisir</p><p id=\"blank\"> &nbsp; </p>"

    private func shown() async -> (ReaderWebController, ReaderWebRecorder) {
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(document(token: 1, content: content))
        #expect(await until { recorder.ready == [1] })
        return (controller, recorder)
    }

    private func run(_ script: String, in controller: ReaderWebController) async throws {
        _ = try await evaluate(script + " return true;", in: controller)
    }

    private func select(_ id: String, in controller: ReaderWebController) async throws {
        try await run("window.getSelection().selectAllChildren(document.getElementById('\(id)'));", in: controller)
    }

    @Test func aSelectionIsReportedUntilItIsCleared() async throws {
        let (controller, _) = await shown()
        #expect(!controller.isSelectingText)
        try await select("text", in: controller)
        #expect(await until { controller.isSelectingText }, "a selected text was not reported")
        #expect(controller.contentOwnsDrag, "the page swipe must leave the drag to the selection")
        // A touch on the page keeps it while the text is still selected (the drag of a selection handle).
        try await run("document.body.dispatchEvent(new Event('touchstart', { bubbles: true }));", in: controller)
        try await run("await new Promise((done) => setTimeout(done, 50));", in: controller) // a wrong report would be here by now
        #expect(controller.isSelectingText)
        try await run("window.getSelection().removeAllRanges();", in: controller)
        #expect(await until { !controller.isSelectingText }, "a cleared selection must give the swipe back")
        #expect(!controller.contentOwnsDrag)
    }

    @Test func aLongPressCountsUntilTheNextTouchWithNoSelection() async throws {
        let (controller, _) = await shown()
        // No timer: its report 1.5 s later could come before a slow machine looks at the first one.
        try await run(
            "window.setTimeout = () => 0; document.body.dispatchEvent(new Event('contextmenu', { bubbles: true }));", in: controller
        )
        #expect(await until { controller.isSelectingText }, "a long press was not reported")
        try await run("document.body.dispatchEvent(new Event('touchstart', { bubbles: true }));", in: controller)
        #expect(await until { !controller.isSelectingText })
    }

    /// Only blanks selected is no selection; the text selected first proves that the reports do arrive.
    @Test func blanksAreNoSelection() async throws {
        let (controller, _) = await shown()
        try await select("text", in: controller)
        #expect(await until { controller.isSelectingText })
        try await select("blank", in: controller)
        #expect(await until { !controller.isSelectingText })
    }

    /// The web process dies with a text selected: the page loaded again has no selection and reports nothing, so the app forgets it.
    @Test func aPageReloadedAfterItsProcessDiedHasNoSelection() async throws {
        let (controller, recorder) = await shown()
        try await select("text", in: controller)
        #expect(await until { controller.isSelectingText })
        controller.contentProcessTerminated()
        #expect(!controller.isSelectingText, "the page swipe would stay dead")
        #expect(await until { recorder.ready == [1, 1] })
        #expect(!controller.isSelectingText)
    }

    @Test func aNewDocumentStartsWithNoSelection() async throws {
        let (controller, recorder) = await shown()
        try await select("text", in: controller)
        #expect(await until { controller.isSelectingText })
        controller.show(document(token: 2, content: content)) // a page change
        #expect(!controller.isSelectingText, "the first swipe on the new page must work")
        #expect(await until { recorder.ready == [1, 2] })
        #expect(!controller.isSelectingText)
    }
}
