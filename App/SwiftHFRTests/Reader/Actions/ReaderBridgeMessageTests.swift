import Foundation
@testable import SwiftHFR
import Testing

/// The typed bridge: ten known names, exact shapes, everything else rejected (LOT-087, audit C14).
struct ReaderBridgeMessageTests {
    private func decode(_ body: Any) -> Result<ReaderBridgeMessage.Decoded, ReaderBridgeMessage.Failure> {
        do throws(ReaderBridgeMessage.Failure) { return .success(try ReaderBridgeMessage.decode(body)) } catch { return .failure(error) }
    }

    @Test func everyKnownMessageDecodes() {
        #expect(decode(["type": "ready", "token": 3]) == .success(.init(token: 3, message: .ready)))
        #expect(decode(["type": "tap", "token": 3, "url": "https://x.test/a.png"])
            == .success(.init(token: 3, message: .tap(url: "https://x.test/a.png"))))
        #expect(decode(["type": "video", "token": 3, "post": 42, "index": 0])
            == .success(.init(token: 3, message: .video(post: 42, index: 0))))
        #expect(decode(["type": "menu", "token": 3, "post": 42, "source": "message"])
            == .success(.init(token: 3, message: .menu(post: 42, source: .message, anchor: nil))))
        #expect(decode(["type": "menu", "token": 3, "post": 42, "source": "avatar"])
            == .success(.init(token: 3, message: .menu(post: 42, source: .avatar, anchor: nil))))
        #expect(decode(["type": "position", "token": 3, "post": 42])
            == .success(.init(token: 3, message: .position(post: 42))))
        #expect(decode(["type": "images", "token": 3, "urls": ["a", 7, "b"] as [Any]])
            == .success(.init(token: 3, message: .images(["a", nil, "b"]))))
        #expect(decode(["type": "quote", "token": 3, "post": 42, "text": "tout le monde", "bold": false])
            == .success(.init(token: 3, message: .quote(post: 42, text: "tout le monde", bold: false))))
        #expect(decode(["type": "quote", "token": 3, "post": 42, "text": "a\nb", "bold": true])
            == .success(.init(token: 3, message: .quote(post: 42, text: "a\nb", bold: true))))
        #expect(decode(["type": "edge", "token": 3, "bottom": true])
            == .success(.init(token: 3, message: .edge(atBottom: true))))
        #expect(decode(["type": "edge", "token": 3, "bottom": false])
            == .success(.init(token: 3, message: .edge(atBottom: false))))
        #expect(decode(["type": "scroller", "token": 3, "inside": true])
            == .success(.init(token: 3, message: .scroller(inside: true))))
        #expect(decode(["type": "scroller", "token": 3, "inside": false])
            == .success(.init(token: 3, message: .scroller(inside: false))))
    }

    /// #1037: the tap of a YouTube thumbnail card carries the link; the app re-checks it, so only a string of a sane length decodes.
    @Test func aVideoLinkTapCarriesOnlyAString() {
        #expect(decode(["type": "videolink", "token": 3, "url": "https://youtu.be/abc123"])
            == .success(.init(token: 3, message: .videoLink(url: "https://youtu.be/abc123"))))
        #expect(decode(["type": "videolink", "token": 3]) == .failure(.invalidPayload))
        #expect(decode(["type": "videolink", "token": 3, "url": 7]) == .failure(.invalidPayload))
        #expect(decode(["type": "videolink", "token": 3, "url": String(repeating: "a", count: 5_000)]) == .failure(.invalidPayload))
        #expect(ReaderBridgeMessage.videoLink(url: "https://youtu.be/abc123").isTapAction)
    }

    /// #1682: the tap of a personal smiley carries its code and its address as strings of a sane length; both are claims the app
    /// checks again, and it is a tap an open composer drops.
    @Test func aSmileyTapCarriesTwoStringsOfBoundedLength() {
        let src = "https://forum-images.hardware.fr/images/perso/user6.gif"
        #expect(decode(["type": "smiley", "token": 3, "code": "[:user6]", "src": src])
            == .success(.init(token: 3, message: .smiley(code: "[:user6]", src: src))))
        #expect(decode(["type": "smiley", "token": 3, "src": src]) == .failure(.invalidPayload))
        #expect(decode(["type": "smiley", "token": 3, "code": "[:user6]"]) == .failure(.invalidPayload))
        #expect(decode(["type": "smiley", "token": 3, "code": 7, "src": src]) == .failure(.invalidPayload))
        #expect(decode(["type": "smiley", "token": 3, "code": "[:user6]", "src": 7]) == .failure(.invalidPayload))
        #expect(decode(["type": "smiley", "token": 3, "code": String(repeating: "a", count: 201), "src": src])
            == .failure(.invalidPayload))
        #expect(decode(["type": "smiley", "token": 3, "code": "[:user6]", "src": String(repeating: "a", count: 5_000)])
            == .failure(.invalidPayload))
        #expect(ReaderBridgeMessage.smiley(code: "[:user6]", src: src).isTapAction)
    }

    /// Issue #820: the end of the page is a real boolean, nothing else; it is no tap, so an open composer lets it through.
    @Test func thePageEndNeedsARealBooleanAndIsNoTap() {
        #expect(decode(["type": "edge", "token": 3]) == .failure(.invalidPayload))
        #expect(decode(["type": "scroller", "token": 3]) == .failure(.invalidPayload))
        #expect(decode(["type": "scroller", "token": 3, "inside": NSNumber(value: 1)]) == .failure(.invalidPayload))
        #expect(decode(["type": "edge", "token": 3, "bottom": NSNumber(value: 1)]) == .failure(.invalidPayload))
        #expect(decode(["type": "edge", "token": 3, "bottom": "true"]) == .failure(.invalidPayload))
        #expect(!ReaderBridgeMessage.edge(atBottom: true).isTapAction)
        #expect(!ReaderBridgeMessage.scroller(inside: true).isTapAction)
    }

    @Test func aQuoteNeedsAMessageANonBlankTextOfBoundedSizeAndARealBoolean() {
        let fine: [String: Any] = ["type": "quote", "token": 3, "post": 42, "text": "x", "bold": true]
        func variant(_ key: String, _ value: Any?) -> [String: Any] {
            var body = fine
            body[key] = value
            return body
        }
        #expect(decode(variant("post", nil)) == .failure(.invalidPayload))
        #expect(decode(variant("post", 0)) == .failure(.invalidPayload))
        #expect(decode(variant("post", "42")) == .failure(.invalidPayload))
        #expect(decode(variant("text", nil)) == .failure(.invalidPayload))
        #expect(decode(variant("text", 7)) == .failure(.invalidPayload))
        #expect(decode(variant("text", " \n\t ")) == .failure(.invalidPayload))
        #expect(decode(variant("text", String(repeating: "a", count: ReaderBridgeMessage.maximumQuoteText + 1)))
            == .failure(.invalidPayload))
        let longest = String(repeating: "a", count: ReaderBridgeMessage.maximumQuoteText)
        #expect(decode(variant("text", longest)) == .success(.init(token: 3, message: .quote(post: 42, text: longest, bold: true))))
        #expect(decode(variant("bold", nil)) == .failure(.invalidPayload))
        // `1` and `"true"` are not booleans: only the page's own `true` / `false` count.
        #expect(decode(variant("bold", NSNumber(value: 1))) == .failure(.invalidPayload))
        #expect(decode(variant("bold", "true")) == .failure(.invalidPayload))
    }

    @Test func unknownNamesAreRejected() {
        #expect(decode(["type": "eval", "token": 1, "code": "alert(1)"]) == .failure(.unknownType))
        #expect(decode(["type": "Menu", "token": 1, "post": 1, "source": "message"]) == .failure(.unknownType))
        #expect(decode(["type": "", "token": 1]) == .failure(.unknownType))
    }

    @Test func malformedBodiesAreRejected() {
        #expect(decode("menu") == .failure(.malformed))
        #expect(decode(42) == .failure(.malformed))
        #expect(decode([Any]()) == .failure(.malformed))
        #expect(decode(["token": 1]) == .failure(.malformed))
        #expect(decode(["type": "ready"]) == .failure(.malformed))
        #expect(decode(["type": 5, "token": 1]) == .failure(.malformed))
        #expect(decode(["type": "ready", "token": "1"]) == .failure(.malformed))
        #expect(decode(["type": "ready", "token": true]) == .failure(.malformed))
        #expect(decode(["type": "ready", "token": 1.5]) == .failure(.malformed))
    }

    @Test func aMenuMessageCarriesTheRectangleOfItsButton() {
        let body: [String: Any] = [
            "type": "menu", "token": 3, "post": 42, "source": "message", "x": 300.5, "y": -4, "width": 32, "height": 30
        ]
        #expect(decode(body) == .success(.init(
            token: 3, message: .menu(post: 42, source: .message, anchor: CGRect(x: 300.5, y: -4, width: 32, height: 30))
        )))
    }

    @Test func aBadRectangleOpensTheMenuUnanchoredInsteadOfAtAForgedPlace() {
        let good: [String: Any] = ["type": "menu", "token": 3, "post": 42, "source": "message", "x": 1, "y": 2, "width": 3, "height": 4]
        let bad: [[String: Any]] = [
            ["x": true], ["x": "1"], ["x": Double.nan], ["x": Double.infinity], ["width": -1], ["height": -0.5],
            ["y": 1e9], ["width": NSNull()], ["x": kCFBooleanTrue as Any]
        ]
        for patch in bad {
            #expect(decode(good.merging(patch) { $1 }) == .success(.init(
                token: 3, message: .menu(post: 42, source: .message, anchor: nil)
            )), "\(patch)")
        }
        var partial = good
        partial["height"] = nil
        #expect(decode(partial) == .success(.init(token: 3, message: .menu(post: 42, source: .message, anchor: nil))))
    }

    @Test func aKnownNameWithAWrongPayloadIsRejectedWhole() {
        let base: [String: Any] = ["type": "menu", "token": 1]
        #expect(decode(base) == .failure(.invalidPayload))
        #expect(decode(base.merging(["post": 42, "source": "other"]) { $1 }) == .failure(.invalidPayload))
        #expect(decode(base.merging(["post": 42]) { $1 }) == .failure(.invalidPayload))
        #expect(decode(base.merging(["post": 0, "source": "message"]) { $1 }) == .failure(.invalidPayload))
        #expect(decode(base.merging(["post": -3, "source": "message"]) { $1 }) == .failure(.invalidPayload))
        #expect(decode(base.merging(["post": "42", "source": "message"]) { $1 }) == .failure(.invalidPayload))
        #expect(decode(base.merging(["post": 4.2, "source": "message"]) { $1 }) == .failure(.invalidPayload))
        #expect(decode(base.merging(["post": true, "source": "message"]) { $1 }) == .failure(.invalidPayload))
        #expect(decode(["type": "video", "token": 1, "post": 42, "index": -1]) == .failure(.invalidPayload))
        #expect(decode(["type": "video", "token": 1, "post": 42]) == .failure(.invalidPayload))
        #expect(decode(["type": "position", "token": 1]) == .failure(.invalidPayload))
        #expect(decode(["type": "position", "token": 1, "post": 0]) == .failure(.invalidPayload))
        #expect(decode(["type": "position", "token": 1, "post": "42"]) == .failure(.invalidPayload))
        #expect(decode(["type": "tap", "token": 1]) == .failure(.invalidPayload))
        #expect(decode(["type": "tap", "token": 1, "url": 5]) == .failure(.invalidPayload))
        #expect(decode(["type": "images", "token": 1, "urls": "a"]) == .failure(.invalidPayload))
    }

    @Test func theImageListIsBounded() throws {
        let urls = Array(repeating: "a", count: ReaderBridgeMessage.maximumImages + 10) as [Any]
        let decoded = try ReaderBridgeMessage.decode(["type": "images", "token": 1, "urls": urls])
        guard case .images(let kept) = decoded.message else { Issue.record("not images"); return }
        #expect(kept.count == ReaderBridgeMessage.maximumImages)
    }
}
