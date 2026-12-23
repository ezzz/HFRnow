import Foundation
@testable import SwiftHFR
import Testing

private let rehostMedium = "https://img3.super-h.fr/images/2024/01/01/f0e1d2c3b4a5.md.jpg"
private let rehostFull = "https://img3.super-h.fr/images/2024/01/01/f0e1d2c3b4a5.jpg"

/// Which image of a page the viewer may open (LOT-109): the page's list is a claim, policy C decides.
struct ImageGalleryTests {
    private func build(
        _ sources: [String], selected: Int, consented: Set<String> = [], auto: Bool = false
    ) -> GalleryImage? {
        ImageGallery.build(sources: sources, selected: selected, consented: consented, autoLoadsThirdParty: auto)
    }

    @Test func onlyTheTappedPictureOpens() {
        let sources = ["https://i.imgur.com/a.jpg", "https://i.imgur.com/b.jpg", "https://i.imgur.com/c.jpg"]
        #expect(build(sources, selected: 2, consented: [sources[0], sources[2]])?.shown.absoluteString == sources[2])
        #expect(build(sources, selected: 1, consented: [sources[0], sources[2]]) == nil)
    }

    @Test func theSettingThatLoadsThirdPartiesLetsEveryPictureIn() {
        let sources = ["https://i.imgur.com/a.jpg", "https://i.imgur.com/b.jpg"]
        #expect(build(sources, selected: 1, auto: true)?.shown.absoluteString == sources[1])
        #expect(build(sources, selected: 1, auto: false) == nil)
    }

    @Test func aBlockedAddressNeverOpensWhateverTheConsent() {
        let lan = "http://192.168.1.1/admin.png"
        let forum = "https://forum-images.hardware.fr/images/a.png"
        #expect(build([lan, forum], selected: 1, consented: [lan], auto: true)?.shown.absoluteString == forum)
        #expect(build([lan, forum], selected: 0, consented: [lan], auto: true) == nil)
    }

    @Test func anIndexOutsideTheListOpensNothing() {
        #expect(build(["https://forum-images.hardware.fr/images/a.png"], selected: 1) == nil)
        #expect(build(["https://forum-images.hardware.fr/images/a.png"], selected: -1) == nil)
        #expect(build([], selected: 0) == nil)
    }

    @Test func aRehostThumbnailAsksForTheFullSizeImageAndKeepsTheThumbnailAsFallback() throws {
        let thumb = "https://reho.st/thumb/self/abc.jpg"
        let image = try #require(build([thumb], selected: 0, consented: [thumb]))
        #expect(image.full.absoluteString == "https://reho.st/self/abc.jpg")
        #expect(image.shown.absoluteString == thumb)
        #expect(image.allowsThirdParty)
    }

    @Test func anImg3MediumImageAsksForTheFullSizeImageAndKeepsTheMediumAsFallback() throws {
        let medium = "https://img3.super-h.fr/images/2024/01/01/f0e1d2c3b4a5.md.jpg"
        let image = try #require(build([medium], selected: 0, consented: [medium]))
        #expect(image.full.absoluteString == "https://img3.super-h.fr/images/2024/01/01/f0e1d2c3b4a5.jpg")
        #expect(image.shown.absoluteString == medium)
    }

    @Test func aHostWithoutRewriteRuleKeepsItsURL() throws {
        let url = "https://i.imgur.com/a.jpg"
        let image = try #require(build([url], selected: 0, consented: [url]))
        #expect(image.full == image.shown)
    }

    @Test func aForumImageNeverAllowsAThirdPartyRedirect() throws {
        let url = "https://forum-images.hardware.fr/images/a.png"
        let image = try #require(build([url], selected: 0))
        #expect(image.allowsThirdParty == false)
    }

    @Test func theFullSizeResolverRewritesARenditionAndLeavesOtherURLsAlone() throws {
        #expect(ImageGallery.fullSize(of: try #require(URL(string: rehostMedium))).absoluteString == rehostFull)
        let plain = try #require(URL(string: "https://i.imgur.com/a.jpg"))
        #expect(ImageGallery.fullSize(of: plain) == plain)
    }
}
