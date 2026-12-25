import Foundation
@testable import SwiftHFR
import Testing
import UIKit

/// #2052: a link of a message takes the exact accent, as legacy (`--color-action`, `style-liste-light.css:339-341` @ 87fe0d1c), whatever
/// its contrast; it replaces the derived colour of #1374. The keyword colour of a code block is the same (`LinkItem.m:265`).
@MainActor
@Suite(.serialized)
struct ReaderLinkColourWebTests: ReaderWebTesting {
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func aLinkIsTheAccentAtTheDefaultHue(style: UIUserInterfaceStyle) async throws {
        let content = """
            <p><a href="https://example.com/x">lien</a></p>\
            <table class="code"><tr class="none"><td><ol class="olcode"><li><span style="color:blue">x</span></li></ol></td></tr></table>
            """
        let (controller, recorder) = makeController(transport: imageTransport())
        recorder.window?.overrideUserInterfaceStyle = style
        let appearance = ThemeAppearance.standard
        controller.theme = appearance
        controller.show(document(token: 1, content: content))
        #expect(await until { recorder.ready == [1] })
        let accent = (style == .dark ? appearance.nightAccent : appearance.dayAccent).cssRGB
        let colours = "return ['.content a', '.olcode span'].map((s) => getComputedStyle(document.querySelector(s)).color);"
        #expect(await until(async: { (try? await self.evaluate(colours, in: controller)) as? [String] == [accent, accent] }))
    }
}
