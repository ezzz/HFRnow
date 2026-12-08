import Foundation
import Testing
@testable import HFRModels

/// The delete link is checked before it is kept, and never describes itself (#1754, ADR 0013 Amendment 8).
struct RehostDeleteLinkTests {
    private static let secret = "https://img.example/image/AbCdF/delete/0123456789abcdef"

    @Test func theHostsShapeIsKept() throws {
        let link = try #require(RehostDeleteLink(Self.secret, host: "IMG.example"))
        #expect(link.url.absoluteString == Self.secret)
    }

    private static let rejected: [String] = [
        "http://img.example/image/AbCdF/delete/tok", "https://other.example/image/AbCdF/delete/tok",
        "https://img.example:8443/image/AbCdF/delete/tok", "https://user@img.example/image/AbCdF/delete/tok",
        "https://img.example/image/AbCdF/delete/tok?x=1", "https://img.example/image/AbCdF/delete/tok#f",
        "https://img.example/image/AbCdF/delete/", "https://img.example/image//delete/tok",
        "https://img.example/image/AbCdF/delete/tok/more", "https://img.example/album/AbCdF/delete/tok",
        "https://img.example/image/../delete/tok", "/image/AbCdF/delete/tok", "", "not a url"
    ]

    @Test(arguments: rejected)
    func anythingElseIsDropped(text: String) {
        #expect(RehostDeleteLink(text, host: "img.example") == nil)
    }

    @Test func nilOrNoHostIsDropped() {
        #expect(RehostDeleteLink(nil, host: "img.example") == nil)
        #expect(RehostDeleteLink(Self.secret, host: "") == nil)
    }

    @Test func itNeverPrintsTheLink() throws {
        let link = try #require(RehostDeleteLink(Self.secret, host: "img.example"))
        var dumped = ""
        dump(link, to: &dumped)
        for text in [String(describing: link), String(reflecting: link), "\(link)", dumped, String(describing: [link])] {
            #expect(!text.contains("0123456789abcdef") && !text.contains("/delete/"), "a printed link leaks the secret")
            #expect(text.contains("[redacted]"))
        }
    }
}
