import Foundation
@testable import SwiftHFR
import Testing

/// #1682 (legacy `LinkItem.m:100-124` @ 87fe0d1c): a tap on a personal smiley of a message opens the smiley sheet. The page's `alt`
/// and `src` are claims, so the app opens it only for a smiley code and a personal smiley of the forum's image host (legacy wired
/// the `images/perso/` smileys alone), and the web view never navigates.
@MainActor
struct ReaderSmileyTapTests: ReaderWebTesting {
    private static let host = "https://forum-images.hardware.fr"

    // MARK: The checks on the page's claims

    @Test func aPersonalSmileyOfTheForumOpensTheSheet() throws {
        let tapped = try #require(ReaderSmileyTap.checked(code: "[:user6]", src: "\(Self.host)/images/perso/user6.gif"))
        #expect(tapped.code == "[:user6]")
        #expect(tapped.imageURL.absoluteString == "\(Self.host)/images/perso/user6.gif")
        // A numbered smiley of a member, in a sub-folder, with a space and an apostrophe in its name (`R56b`, the sanitiser's test).
        let numbered = try #require(ReaderSmileyTap.checked(
            code: "[:it's me]", src: "\(Self.host)/images/perso/3/%5B:it's%20me%5D"
        ))
        #expect(numbered.code == "[:it's me]")
    }

    @Test(arguments: [
        // A standard smiley is a plain image (legacy only wired `images/perso/`).
        ("[:jap]", "https://forum-images.hardware.fr/images/smilies/jap.gif"),
        ("[:user6]", "https://forum-images.hardware.fr/icones/smilies/jap.gif"),
        // Another host, a lookalike host, a plain-http address and one with user info.
        ("[:user6]", "https://example.org/images/perso/user6.gif"),
        ("[:user6]", "https://forum-images.hardware.fr.example.org/images/perso/user6.gif"),
        ("[:user6]", "http://forum-images.hardware.fr/images/perso/user6.gif"),
        ("[:user6]", "https://user@forum-images.hardware.fr/images/perso/user6.gif"),
        // Not a smiley code.
        ("user6", "https://forum-images.hardware.fr/images/perso/user6.gif"),
        ("[:]", "https://forum-images.hardware.fr/images/perso/user6.gif"),
        ("", "https://forum-images.hardware.fr/images/perso/user6.gif"),
        // Not an address.
        ("[:user6]", ""), ("[:user6]", "javascript:alert(1)"),
        // A port, and a path that climbs out of the personal smileys.
        ("[:user6]", "https://forum-images.hardware.fr:8443/images/perso/user6.gif"),
        ("[:user6]", "https://forum-images.hardware.fr/images/perso/../../avatars/x.gif")
    ])
    func aClaimThatIsNotAPersonalSmileyOpensNothing(code: String, src: String) {
        #expect(ReaderSmileyTap.checked(code: code, src: src) == nil, "\(code) \(src)")
    }

    // MARK: The controller

    @Test func theControllerHandsASmileyToTheScreenOnlyWhenTheClaimsHold() throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        _ = controller.handle(.smiley(code: "[:user6]", src: "\(Self.host)/images/perso/user6.gif"), in: document(token: 1))
        #expect(recorder.smileys.map(\.code) == ["[:user6]"])
        _ = controller.handle(.smiley(code: "[:user6]", src: "https://example.org/images/perso/user6.gif"), in: document(token: 1))
        _ = controller.handle(.smiley(code: "nope", src: "\(Self.host)/images/perso/user6.gif"), in: document(token: 1))
        #expect(recorder.smileys.count == 1, "a claim the app does not accept opens no sheet")
    }

    /// Under an open composer a tap opens nothing (#653), the smiley's too.
    @Test func anOpenComposerDropsTheTap() {
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.ignoresPageTaps = true
        _ = controller.handle(.smiley(code: "[:user6]", src: "\(Self.host)/images/perso/user6.gif"), in: document(token: 1))
        #expect(recorder.smileys.isEmpty)
    }

    // MARK: `reader.js` in a real web view

    /// The tap on a loaded personal smiley sends its code and the address it was loaded from, also when a link wraps it (legacy
    /// returns `false` from the `onClick`, so the link is not followed); the page never navigates and no link opens.
    @Test func aTapOnAPersonalSmileyReachesTheScreen() async throws {
        let content = """
            <p>a <a class="cLink" href="https://example.org/page"><img src="\(Self.host)/images/perso/user6.gif" alt="[:user6]" \
            title="[:user6]" class="smileycustom"></a> b
            <img src="\(Self.host)/images/smilies/jap.gif" alt=":jap:" title=":jap:"></p>
            """
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(document(token: 1, content: content))
        #expect(await until { recorder.ready == [1] })
        #expect(await settled(controller))

        // VoiceOver: the personal smiley is a named button, a standard one stays a plain image (#1682 acceptance criteria).
        let role = "const s = document.querySelector('img.smileycustom'); return [s.getAttribute('role'), s.getAttribute('aria-label')];"
        let named = try #require(try await evaluate(role, in: controller) as? [String])
        #expect(named == ["button", "Smiley [:user6], ouvrir la fiche"])
        let plain = try await evaluate("return document.querySelector('img[alt=\":jap:\"]').getAttribute('role');", in: controller)
        #expect(plain == nil || plain is NSNull)

        _ = try await evaluate("document.querySelector('img.smileycustom').click(); return true;", in: controller)
        #expect(await until { recorder.smileys.count == 1 })
        #expect(recorder.smileys.first?.code == "[:user6]")
        #expect(recorder.smileys.first?.imageURL.absoluteString == "\(Self.host)/images/perso/user6.gif")
        #expect(recorder.links.isEmpty, "the link around the smiley was not followed, and the web view never navigated")
    }
}
