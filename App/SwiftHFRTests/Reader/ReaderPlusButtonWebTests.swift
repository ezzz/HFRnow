import Foundation
import HFRModels
@testable import SwiftHFR
import Testing
import UIKit

/// #1068 in the real reader: the message "+" is drawn at legacy's size, a 16 px cross with 2 px strokes
/// (`plus-tinted@2x.png`, measured: 64 px, an opaque 16 pt cross with 4 px strokes; `style-liste-dark.css:590-595` @ 87fe0d1c), in a tap
/// box of at least 32 px (44 px here), without growing the header, and it does not follow the reader's text size (legacy's does not).
@MainActor
@Suite(.serialized)
struct ReaderPlusButtonWebTests: ReaderWebTesting {
    private func document(token: Int, withMenu: Bool) -> ReaderDocument {
        let message = ReaderMessage(
            numreponse: 1, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil, content: MessageContent(html: "<p>texte</p>")
        )
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: [message])
        let options = ReaderRenderOptions(showsMessageMenus: withMenu)
        return ReaderDocument(
            token: token, html: TopicHTMLBuilder.document(for: page, token: token, options: options), anchor: nil,
            keepsScrollPosition: false
        )
    }

    /// [header height, button width, button height, cross width, cross height, stroke width, cross colour is the action colour (1),
    ///  cross is centred in the button (1)]; empty without a button.
    private let probe = """
        const header = document.querySelector('.message .header');
        const button = header.querySelector('.menu-button');
        if (!button) { return JSON.stringify([header.getBoundingClientRect().height]); }
        const icon = button.querySelector('svg'), path = icon.querySelector('path');
        const b = button.getBoundingClientRect(), i = icon.getBoundingClientRect();
        const probe = document.createElement('i');
        probe.style.color = 'var(--action)';
        document.body.appendChild(probe);
        const action = getComputedStyle(probe).color;
        probe.remove();
        const centred = Math.abs((i.left + i.width / 2) - (b.left + b.width / 2)) < 0.5
            && Math.abs((i.top + i.height / 2) - (b.top + b.height / 2)) < 0.5;
        return JSON.stringify([header.getBoundingClientRect().height, b.width, b.height, i.width, i.height,
                               parseFloat(getComputedStyle(path).strokeWidth), getComputedStyle(path).stroke === action ? 1 : 0,
                               centred ? 1 : 0]);
        """

    private func measure(withMenu: Bool, token: Int, scale: Double? = nil) async -> [Double] {
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(document(token: token, withMenu: withMenu))
        guard await until({ recorder.ready == [token] }) else { return [] }
        if let scale {
            _ = try? await evaluate("document.documentElement.style.setProperty('--text-scale', '\(scale)'); return true;", in: controller)
        }
        let json = (try? await evaluate(probe, in: controller)) as? String ?? "[]"
        return (try? JSONDecoder().decode([Double].self, from: Data(json.utf8))) ?? []
    }

    @Test func thePlusIsALegacySizeCrossInATapBoxAndTheHeaderKeepsItsHeight() async {
        let without = await measure(withMenu: false, token: 1)
        let seen = await measure(withMenu: true, token: 2)
        #expect(without.count == 1 && seen.count == 8, "without: \(without), seen: \(seen)")
        guard without.count == 1, seen.count == 8 else { return }
        #expect(abs(seen[0] - without[0]) <= 1, "the header is \(seen[0]) px with the button, \(without[0]) without")
        #expect(seen[1] >= 32 && seen[2] >= 32, "tap box: \(seen[1]) x \(seen[2])")
        #expect(seen[3] == 16 && seen[4] == 16, "cross: \(seen[3]) x \(seen[4])")
        #expect(seen[5] == 2, "stroke: \(seen[5])")
        #expect(seen[6] == 1, "the cross is not drawn in the action colour")
        #expect(seen[7] == 1, "the cross is not centred in its box")
    }

    /// #2052: the date and the empty part of the header open the message's menu too (`touchHeaderMessage(this,'message')`,
    /// `templatev2.htm:6-8` @ 87fe0d1c); the pseudo, which keeps the width of its text, does not.
    @Test func aTapOnTheDateOrTheEmptyPartOfTheHeaderOpensTheMenu() async throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        var opened: [MessageMenuSource] = []
        controller.events.menu = { post, source, anchor, _ in
            if post == 1, let anchor, anchor.width > 0 { opened.append(source) }
        }
        controller.show(document(token: 6, withMenu: true))
        #expect(await until { recorder.ready == [6] })
        _ = try await evaluate("document.querySelector('.author').click(); return true;", in: controller)
        _ = try await evaluate("document.querySelector('.date').click(); return true;", in: controller)
        #expect(await until { opened == [.message] })
        let empty = """
            const author = document.querySelector('.author').getBoundingClientRect();
            const target = document.elementFromPoint(author.right + 12, author.top + author.height / 2);
            target.click();
            return target.closest('.author') === null;
            """
        #expect(try await evaluate(empty, in: controller) as? Bool == true)
        #expect(await until { opened == [.message, .message] })
    }

    /// The smallest reader text size (70 %): the avatar is at its smallest, the button's margin box must still be under it.
    @Test func theHeaderKeepsItsHeightAtTheSmallestTextSize() async {
        let without = await measure(withMenu: false, token: 4, scale: 0.7)
        let seen = await measure(withMenu: true, token: 5, scale: 0.7)
        #expect(without.count == 1 && seen.count == 8, "without: \(without), seen: \(seen)")
        guard without.count == 1, seen.count == 8 else { return }
        #expect(abs(seen[0] - without[0]) <= 1, "the header is \(seen[0]) px with the button, \(without[0]) without, at 70 %")
    }

    @Test func theCrossIgnoresTheReaderTextSize() async {
        let seen = await measure(withMenu: true, token: 3, scale: 3)
        #expect(seen.count == 8, "seen: \(seen)")
        guard seen.count == 8 else { return }
        #expect(seen[3] == 16 && seen[4] == 16 && seen[5] == 2, "at 300 %: \(seen)")
    }

    /// #1678 review: at every text size the cross stays above the message text, also when a long pseudo wraps the header (the
    /// "+" then sits on its own line: its box must keep the avatar's height), and the tap box never starts above its message (it
    /// would take the previous message's count bubble taps). #1767: the "+" that wraps alone stays at the right, where it was.
    @Test(arguments: [(0.7, false), (1.0, false), (1.3, true), (3.0, false)])
    func theCrossStaysAboveTheTextAndTheBoxInsideTheMessage(scale: Double, wraps: Bool) async {
        let (controller, recorder) = makeController(transport: imageTransport())
        let token = 20 + Int(scale * 10)
        controller.show(document(token: token, withMenu: true))
        guard await until({ recorder.ready == [token] }) else { return }
        _ = try? await evaluate("document.documentElement.style.setProperty('--text-scale', '\(scale)'); return true;", in: controller)
        // The pseudo grows letter by letter until the "+" alone goes to the next line, whatever the font's widths.
        let script = """
            const rect = (s) => document.querySelector(s).getBoundingClientRect();
            const right = rect('.menu-button').right;
            for (let i = 0; \(wraps) && i < 80 && rect('.menu-button').top < rect('.avatar-wrap').bottom; i++) {
                document.querySelector('.author').textContent += 'n';
            }
            return JSON.stringify([rect('.content p').top - rect('.menu-button svg').bottom,
                                   rect('.menu-button').top - rect('article.message').top,
                                   rect('.menu-button').top - rect('.avatar-wrap').bottom,
                                   rect('.date').bottom - rect('.menu-button').top,
                                   rect('.menu-button').right - right]);
            """
        let json = (try? await evaluate(script, in: controller)) as? String ?? "[]"
        let seen = (try? JSONDecoder().decode([Double].self, from: Data(json.utf8))) ?? []
        #expect(seen.count == 5, "seen: \(seen)")
        guard seen.count == 5 else { return }
        #expect(seen[0] >= -0.5, "the cross overlaps the text by \(-seen[0]) px at \(scale)")
        #expect(seen[1] >= -0.5, "the tap box starts \(-seen[1]) px above the message at \(scale)")
        guard wraps else { return }
        #expect(seen[2] >= 0 && seen[3] <= 0.5, "the \"+\" is not alone on its line: \(seen)")
        #expect(abs(seen[4]) <= 1, "the wrapped \"+\" moved \(seen[4]) px sideways at \(scale)")
    }

    /// #1767: neither the avatar's tap area nor the "+"'s reaches the message above, nor its count bubble, at any text size (`body` is
    /// the Dynamic Type body size). At 300 % the avatar's started 4 to 8 px above its message.
    @Test(arguments: [(0.7, 17), (1.0, 17), (3.0, 17), (3.0, 23)])
    func noHeaderTapAreaReachesTheMessageAbove(scale: Double, body: Int) async throws {
        let (controller, recorder) = makeController(transport: imageTransport())
        let token = 100 + Int(scale * 10) + body
        var messages = (1...2).map { number in
            ReaderMessage(
                numreponse: number, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: 3, content: MessageContent(html: "<p>texte</p>")
            )
        }
        messages[0].quotedByURL = URL(
            string: "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=13&post=5&numreponse=1&quote_only=1&new=0&nojs=0"
        )
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: messages)
        let options = ReaderRenderOptions(showsMessageMenus: true, showsAuthorMenus: true)
        controller.show(ReaderDocument(
            token: token, html: TopicHTMLBuilder.document(for: page, token: token, options: options), anchor: nil,
            keepsScrollPosition: false
        ))
        #expect(await until { recorder.ready == [token] })
        // What a tap finds 2 px above the second message, over its avatar and its "+", and on the first one's bubble: 1 is right.
        let script = """
            const root = document.documentElement;
            root.style.setProperty('--text-scale', '\(scale)');
            root.style.fontSize = '\(body)px';
            const second = document.querySelector('#t2'), bubble = document.querySelector('#t1 a.quoted-bubble');
            // The limit between the two messages at mid-height: centring the second one, almost as tall as the page at 300 %, can leave the
            // bubble above the page, where a hit test finds nothing.
            window.scrollBy(0, second.getBoundingClientRect().top - window.innerHeight / 2);
            const hit = (x, y) => document.elementFromPoint(x, y);
            const middle = (element) => { const r = element.getBoundingClientRect(); return r.left + r.width / 2; };
            const above = second.getBoundingClientRect().top - 2;
            const over = ['.avatar-wrap', '.menu-button'].map((s) => hit(middle(second.querySelector(s)), above));
            const b = bubble.getBoundingClientRect();
            const taps = [b.top + 1, b.top + b.height / 2, b.bottom - 1].map((y) => hit(middle(bubble), y));
            return JSON.stringify([...over.map((e) => e !== null && e.closest('#t1') !== null ? 1 : 0),
                                   ...taps.map((e) => e !== null && e.closest('a.quoted-bubble') === bubble ? 1 : 0),
                                   b.top >= 0 && b.bottom <= window.innerHeight ? 1 : 0]);
            """
        let json = try #require(try await evaluate(script, in: controller) as? String)
        let seen = try JSONDecoder().decode([Int].self, from: Data(json.utf8))
        #expect(seen == [1, 1, 1, 1, 1, 1], "[above the avatar, above the +, bubble top, middle, bottom, bubble in the page]: \(seen)")
    }
}
