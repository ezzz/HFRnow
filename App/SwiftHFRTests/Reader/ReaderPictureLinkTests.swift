import Foundation
import HFRNetwork
@testable import SwiftHFR
import Testing

// The URLs are literals in tests.
// swiftlint:disable:next force_unwrapping
private func link(_ text: String) -> URL { URL(string: text)! }

/// A tap on a posted picture, in a link or not, as legacy (#2052): always the viewer, on the picture itself (`LinkItem.m:172-181`) or, for
/// a small thumbnail of `img3.super-h.fr`, on the same image its link names (`MessagesView.swift:1146-1220` @ 87fe0d1c).
@MainActor
struct ReaderPictureLinkTests: ReaderWebTesting {
    private let base = "https://forum-images.hardware.fr/images"
    private let small = "https://forum-images.hardware.fr/images/small.png"
    private let thumb = "https://img3.super-h.fr/i/2025/snapshot_1.th.png"

    @Test func onlyTheSameImageOfLegacysHostIsLinked() {
        let full = "https://img3.super-h.fr/i/2025/snapshot_1.png"
        #expect(ReaderPictureTap.linkedImage(shown: thumb, link: full) == link(full))
        let upper = "https://IMG3.super-h.fr/I/2025/Snapshot_1.PNG"
        #expect(ReaderPictureTap.linkedImage(shown: thumb, link: upper) == link(upper), "legacy compares in lower case")
        for other in [
            "https://img3.super-h.fr/i/2025/other.png", "https://img3.super-h.fr/image/gd99",
            "https://img3.super-h.fr/i/2025/snapshot_1.jpg",
            "https://example.com/i/2025/snapshot_1.png", "https://img3.super-h.fr/i/2025/snapshot_1.md.png", "javascript:alert(1)", ""
        ] {
            #expect(ReaderPictureTap.linkedImage(shown: thumb, link: other) == nil, "\(other)")
        }
        #expect(ReaderPictureTap.linkedImage(shown: small, link: small) == nil, "another host is never matched")
        #expect(ReaderPictureTap.linkedImage(shown: thumb, link: nil) == nil)
    }

    /// Captures R298a/b/e: an img3 thumbnail inside a link to the Chevereto viewer page opens the viewer on the table's full size.
    @Test func anImg3ThumbnailLinkedToItsPageOpensItsFullSize() {
        let shown = "https://img3.super-h.fr/images/d5e912eb1dcfe4523d4e0ffb8e5e20731b7e016e30e27be7ea040156.th.png"
        #expect(ReaderPictureTap.linkedImage(shown: shown, link: "https://img3.super-h.fr/image/gd99") == nil)
        let image = ImageGallery.build(sources: [shown], selected: 0, consented: [shown], autoLoadsThirdParty: false)
        #expect(image?.full.absoluteString
            == "https://img3.super-h.fr/images/d5e912eb1dcfe4523d4e0ffb8e5e20731b7e016e30e27be7ea040156.png")
    }

    @Test func theMessageCarriesTheLinkAndRejectsABadOne() throws {
        let base: [String: Any] = ["type": "image", "token": 3, "urls": ["a"] as [Any], "index": 0]
        func decoded(_ extra: [String: Any]) -> ReaderBridgeMessage? {
            try? ReaderBridgeMessage.decode(base.merging(extra) { $1 }).message
        }
        #expect(decoded([:]) == .image(urls: ["a"], index: 0, link: nil))
        #expect(decoded(["link": NSNull()]) == .image(urls: ["a"], index: 0, link: nil))
        #expect(decoded(["link": "https://example.com/x"]) == .image(urls: ["a"], index: 0, link: "https://example.com/x"))
        #expect(decoded(["link": 5]) == nil)
        #expect(decoded(["link": ["x"] as [Any]]) == nil)
        let long = "https://example.com/" + String(repeating: "a", count: ReaderBridgeMessage.maximumLinkLength)
        #expect(decoded(["link": long]) == .image(urls: ["a"], index: 0, link: nil))
    }

    /// The picture's own consent covers its linked full size (same host); a picture never allowed opens nothing.
    @Test func theControllerOpensTheViewerOnTheMatchedLinkOnlyWithTheConsentOfThePicture() {
        let (controller, recorder) = makeController(transport: imageTransport(), autoLoad: true)
        let shown = document(token: 2)
        let full = "https://img3.super-h.fr/i/2025/snapshot_1.png"
        _ = controller.handle(.image(urls: [thumb], index: 0, link: full), in: shown)
        #expect(recorder.viewers.last?.shown == link(thumb) && recorder.viewers.last?.full == link(full))
        _ = controller.handle(.image(urls: [small], index: 0, link: "https://example.com/article"), in: shown)
        #expect(recorder.viewers.last?.full == link(small) && recorder.viewers.count == 2 && recorder.links.isEmpty)

        let (strict, strictRecorder) = makeController(transport: imageTransport())
        _ = strict.handle(.image(urls: [thumb], index: 0, link: full), in: shown)
        #expect(strictRecorder.viewers.isEmpty && strictRecorder.links.isEmpty)
    }

    /// `reader.js` in a real web view: a tap on a picture opens the viewer on that picture, whatever the link around it, and the page
    /// never navigates by itself.
    @Test func aTapOnAPictureInsideALinkOpensThePicture() async throws {
        let content = """
            <p><a href="\(base)/big.png"><img class="hfrplusimg" src="\(small)" alt="a"></a></p>
            <p><a href="https://example.com/article"><img class="hfrplusimg" src="\(base)/b.png" alt="b"></a></p>
            <p><img class="hfrplusimg" src="\(base)/c.png" alt="c"></p>
            """
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(document(token: 1, content: content))
        #expect(await until { recorder.ready == [1] })
        #expect(await settled(controller))
        for (index, name) in ["small.png", "b.png", "c.png"].enumerated() {
            _ = try await evaluate("document.querySelectorAll('img.hfrplusimg')[\(index)].click(); return true;", in: controller)
            #expect(await until { recorder.viewers.count == index + 1 })
            #expect(recorder.viewers.last?.full.lastPathComponent == name)
        }
        #expect(recorder.links.isEmpty)
        #expect(controller.webView.url == ReaderWebController.pageURL(token: 1), "the web view never navigated")
    }
}
