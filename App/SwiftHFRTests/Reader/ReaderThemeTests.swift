import Foundation
import HFRModels
import HFRStorage
@testable import SwiftHFR
import Testing
import UIKit

/// The "Thème" colours in the real reader (LOT-121): the window's scheme picks the variant, the app's accent and dark
/// brightness reach the page from the first render, then live without a reload.
@MainActor
@Suite(.serialized)
struct ReaderThemeTests: ReaderWebTesting {
    /// Computed colours of a link and of a quote added to the shown page.
    private let probe = """
        const link = document.createElement('a'); link.href = '#'; document.body.appendChild(link);
        const quote = document.createElement('table'); quote.className = 'quote'; document.body.appendChild(quote);
        const result = [getComputedStyle(link).color, getComputedStyle(quote).backgroundColor];
        link.remove(); quote.remove();
        return result.join('|');
        """

    /// The scaled `--placeholder` surface (it follows the dark brightness; the default quote no longer does, #819).
    private func placeholder(in controller: ReaderWebController) async -> String {
        let script = """
            const probe = document.createElement('div'); probe.style.background = 'var(--placeholder)'; document.body.appendChild(probe);
            const result = getComputedStyle(probe).backgroundColor; probe.remove(); return result;
            """
        return ((try? await evaluate(script, in: controller)) as? String) ?? ""
    }

    private func colours(in controller: ReaderWebController) async -> String {
        ((try? await evaluate(probe, in: controller)) as? String) ?? ""
    }

    /// The page has no quote or code fill (#819, legacy `style-liste.css:329-334`).
    private let none = "rgba(0, 0, 0, 0)"
    private let red = ThemeColor(red: 1, green: 0, blue: 0)
    private let blue = ThemeColor(red: 0, green: 0, blue: 1)

    @Test func theDarkVariantGetsTheNightAccentAndTheScaledSurfacesThenFollowsAChangeLive() async {
        let (controller, recorder) = makeController(transport: imageTransport())
        recorder.window?.overrideUserInterfaceStyle = .dark
        let first = ThemeAppearance(dayAccent: red, nightAccent: blue, darkBrightness: 0)
        controller.theme = first
        controller.show(document(token: 1))
        #expect(await until { recorder.ready == [1] }, "ready: \(recorder.ready)")
        // The dark surfaces scale (at 0 % they are black; the standard grey is 0x2E2F33) but the default quote has no fill (#819).
        // A link is the accent moved until it reads (#1374): the night accent's derived link colour, not the accent itself.
        let expected = "\(first.linkColor(dark: true).cssRGB)|\(none)"
        let firstSeen = await until(async: { await colours(in: controller) == expected })
        let seen = await colours(in: controller)
        #expect(firstSeen, "colours: \(seen)")
        // 0x35363B at 0 %: black.
        let scaled = await until(async: { await placeholder(in: controller) == "rgb(0, 0, 0)" })
        let seenPlaceholder = await placeholder(in: controller)
        #expect(scaled, "placeholder: \(seenPlaceholder)")

        let changed = ThemeAppearance(dayAccent: blue, nightAccent: red, darkBrightness: 1)
        controller.theme = changed
        let liveColours = "\(changed.linkColor(dark: true).cssRGB)|\(none)"
        let live = await until(async: { await colours(in: controller) == liveColours })
        let seenLive = await colours(in: controller)
        #expect(live, "colours: \(seenLive)")
        let scaledLive = await until(async: { await placeholder(in: controller) == "rgb(53, 54, 59)" })
        let seenPlaceholderLive = await placeholder(in: controller)
        #expect(scaledLive, "placeholder: \(seenPlaceholderLive)")
        #expect(recorder.ready == [1])
        #expect(controller.webView.url == ReaderWebController.pageURL(token: 1))
    }

    @Test func theLightVariantGetsTheDayAccentsLink() async {
        let (controller, recorder) = makeController(transport: imageTransport())
        recorder.window?.overrideUserInterfaceStyle = .light
        let appearance = ThemeAppearance(dayAccent: red, nightAccent: blue, darkBrightness: 0)
        controller.theme = appearance
        controller.show(document(token: 2))
        #expect(await until { recorder.ready == [2] }, "ready: \(recorder.ready)")
        // Light surfaces keep their light colour whatever the dark brightness.
        let expected = "\(appearance.linkColor(dark: false).cssRGB)|\(none)"
        let light = await until(async: { await colours(in: controller) == expected })
        let seen = await colours(in: controller)
        #expect(light, "colours: \(seen)")
    }
}
