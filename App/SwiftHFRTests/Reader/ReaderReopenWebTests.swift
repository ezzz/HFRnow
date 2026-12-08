import HFRModels
@testable import SwiftHFR
import Testing
import UIKit
import WebKit

/// #1590: a topic opened again from a list could stay blank (no spinner, no message) although the page reported ready, and
/// every reopen loaded its page twice. A reader pushed after another one gets `onAppear` and `onDisappear` in the same
/// millisecond, before its web view is in a window; these tests replay that sequence on a real web view, ten times in a row
/// as the issue's driver does, on a page with no picture (nothing changes its layout after `ready`).
@MainActor
@Suite(.serialized)
struct ReaderReopenWebTests: ReaderWebTesting {
    private static let opens = 10
    /// What the issue measured: a presented page shows its text within 3 s of `ready accepted`.
    private static let presentation = Duration.seconds(3)

    /// One long message of text only: no avatar, no picture.
    private func textOnly(token: Int) -> ReaderDocument {
        let text = String(repeating: "Un message qui ne contient que du texte, sans aucune image. ", count: 20)
        let message = ReaderMessage(
            numreponse: 7, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>\(text)</p>")
        )
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: [message])
        return ReaderDocument(
            token: token, html: TopicHTMLBuilder.document(for: page, token: token), anchor: nil, keepsScrollPosition: false
        )
    }

    /// Pixels of `image` that differ clearly from its bottom-right corner, which a short text page leaves as its background.
    private static func inkPixels(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 0 }
        let width = cgImage.width, height = cgImage.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return 0 }
        let corner = (width * height - 1) * 4
        let background = (0..<3).map { Int(pixels[corner + $0]) }
        var ink = 0
        for pixel in 0..<(width * height) {
            let offset = pixel * 4
            if (0..<3).contains(where: { abs(Int(pixels[offset + $0]) - background[$0]) > 64 }) { ink += 1 }
        }
        return ink
    }

    /// True once the web view's snapshot holds text, polled until `presentation` after the call.
    private func showsText(_ controller: ReaderWebController) async -> Bool {
        await until(async: {
            guard let image = try? await answer(of: "the web view's snapshot", within: WaitBudget.cap(.seconds(30)), {
                try await controller.webView.takeSnapshot(configuration: nil)
            }) else { return false }
            return Self.inkPixels(of: image) >= 200
        }, timeout: Self.presentation)
    }

    private struct Pushed {
        let controller: ReaderWebController, window: UIWindow
        let left: Int, ready: Bool
    }

    /// The push of #750 / #1590 as SwiftUI does it: `onAppear`, the document, `onDisappear`, then the window.
    private func push(
        token: Int, previous: UIWindow?
    ) async throws -> Pushed {
        previous?.isHidden = true // the reader before it is closed
        let (controller, recorder) = makeController(transport: imageTransport())
        let window = try #require(recorder.window)
        var left = 0
        controller.events.left = { left += 1; controller.stopLoading() }
        controller.events.returned = {}
        controller.webView.removeFromSuperview()
        controller.hasBeenInWindow = false
        controller.viewAppeared()
        controller.show(textOnly(token: token))
        controller.viewDisappeared()
        window.addSubview(controller.webView)
        let ready = await until({ recorder.ready == [token] }, timeout: .seconds(120))
        return Pushed(controller: controller, window: window, left: left, ready: ready)
    }

    /// The issue's test: ten readers pushed one after the other, each shows its text within 3 s of `ready accepted`.
    @Test func tenReadersPushedOneAfterTheOtherEachShowTheirText() async throws {
        var previous: UIWindow?
        var blank: [Int] = []
        for open in 1...Self.opens {
            let pushed = try await push(token: open, previous: previous)
            previous = pushed.window
            #expect(pushed.ready, "open \(open) never reported ready")
            if await !showsText(pushed.controller) { blank.append(open) }
        }
        previous?.isHidden = true
        #expect(blank.isEmpty, "blank 3 s after ready: opens \(blank) of \(Self.opens)")
    }

    /// One open is one load: the disappearance SwiftUI sends before the window cancels nothing, and nothing loads twice.
    @Test func eachPushedReaderLoadsItsPageOnce() async throws {
        var previous: UIWindow?
        for open in 1...Self.opens {
            let pushed = try await push(token: open, previous: previous)
            previous = pushed.window
            #expect(pushed.left == 0, "open \(open) left before its window came")
            #expect(pushed.controller.pageLoads == 1, "open \(open) loaded \(pushed.controller.pageLoads) times")
        }
        previous?.isHidden = true
    }
}
