import Foundation
import HFRModels
@testable import SwiftHFR
import Testing

/// #1237: below 100 % no reader text computes under 11 px (the floor of `TextScale.pointSize`, #1157), and 100 % and above
/// are unchanged. Legacy never goes below 100 % (`Common.swift:314-322` @ 87fe0d1c), so the floor is SwiftHFR's own.
@MainActor
@Suite(.serialized)
struct ReaderTextFloorWebTests: ReaderWebTesting {
    private func floorDocument(token: Int) -> ReaderDocument {
        func message(_ number: Int, quoted: Int?) -> ReaderMessage {
            ReaderMessage(
                numreponse: number, author: "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
                dateText: "27-10-2026 10:00:00", editNote: "auteur le 27-10-2026 à 10:05:00", quotedByCount: quoted,
                content: MessageContent(
                    html: """
                        <div class="container"><table class="oldcitation"><tr class="none">
                        <td><b class="s1">cite<sub>q</sub> :</b><p>cité</p></td></tr></table></div>
                        <table class="code"><tr><td><b class="s1">Code<sub>c</sub> :</b><br />let x = 1</td></tr></table>
                        <table class="fixed"><tr><td>H<sub>2</sub>O<sub>2<sub>n</sub></sub></td></tr></table>
                        <p>texte H<sub>2</sub>O x<sup>2</sup></p>
                        <p>y<sup>2<sup>n</sup></sup></p>
                        <p>z<sup>2<sup>n<sup>k</sup></sup></sup></p>
                        """,
                    signatureHTML: """
                        <br />ma signature <button type="button" class="image-tap">Afficher l'image</button>
                        <a class="image-link" href="https://example.invalid/i.png">https://example.invalid/i.png</a>
                        <table class="code"><tr><td><b class="s1">Code :</b><br />x</td></tr></table> H<sub>2</sub>O
                        <table class="quote-blocked"><tr><td>
                        <b class="s1">bloqué<sub>b</sub></b><br /><br /><p>x</p></td></tr></table>
                        """
                )
            )
        }
        let page = ReaderPage(
            topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1,
            messages: [message(1, quoted: 3), message(2, quoted: nil)]
        )
        let options = ReaderRenderOptions(showsSignatures: true)
        return ReaderDocument(
            token: token, html: TopicHTMLBuilder.document(for: page, token: token, options: options, separatorAfter: 1),
            anchor: nil, keepsScrollPosition: false
        )
    }

    /// One probed element: its name, its selector and its size at 100 % over the root's.
    private struct ProbedElement {
        let name: String
        let selector: String
        let ratio: Double

        init(_ name: String, _ selector: String, _ ratio: Double) {
            self.name = name
            self.selector = selector
            self.ratio = ratio
        }
    }

    /// Name, selector (`::after` for a pseudo-element) and the size at 100 % over the root's: what dev-swift computed before
    /// #1237, from each element's real nesting. The video button is a child of the article, so it follows the
    /// body, not the message text; the signature's children are one 0.85 step further than the message text's.
    private let elements: [ProbedElement] = [
        ProbedElement("content", ".content", 15 / 17.0),
        ProbedElement("date", ".date", 9 / 17.0),
        ProbedElement("author", ".author", 13 / 17.0),
        ProbedElement("quote header", "table.oldcitation b.s1", 0.85 * 15 / 17),
        ProbedElement("badge", ".separator1::after", 0.7),
        ProbedElement("signature", ".signature", 0.85 * 15 / 17),
        ProbedElement("video button", ".videos button.video", 0.85),
        ProbedElement("code header", "table.code b.s1", 0.85 * 0.85 * 15 / 17),
        ProbedElement("signature image button", ".signature button.image-tap", 0.85 * 0.85 * 15 / 17),
        ProbedElement("signature image link", ".signature .image-link", 0.85 * 0.85 * 15 / 17),
        ProbedElement("sub", ".content > p sub", 15 / 17.0 / 1.2),
        ProbedElement("sup", ".content sup", 15 / 17.0 / 1.2),
        ProbedElement("sub in a code block", ".content table.fixed sub", 0.85 * 15 / 17 / 1.2),
        ProbedElement("sub in the signature", ".signature > sub", 0.85 * 15 / 17 / 1.2),
        ProbedElement("sub in a quote header", "table.oldcitation b.s1 sub", 0.85 * 15 / 17 / 1.2),
        ProbedElement("sub in a code header", "table.code b.s1 sub", 0.85 * 0.85 * 15 / 17 / 1.2),
        ProbedElement("nested sup", ".content > p sup sup", 15 / 17.0 / 1.44),
        ProbedElement("third level sup", ".content > p sup sup sup", 15 / 17.0 / 1.728),
        ProbedElement("sub in a blocked quote header in the signature", ".signature table.quote-blocked b.s1 sub", 0.85 * 15 / 17 / 1.2),
        ProbedElement("nested sub in a code block", ".content table.fixed sub sub", 0.85 * 15 / 17 / 1.44),
        ProbedElement("code header in the signature", ".signature table.code b.s1", 0.85 * 0.85 * 0.85 * 15 / 17)
    ]

    /// The computed font size (px) of each element, then the root's. The video nodes are added where the builder puts them
    /// (children of the article, after the message text).
    private func probe(rootPixels: Int?) -> String {
        let list = elements.map { element in
            let selector = element.selector.replacingOccurrences(of: "::after", with: "")
            return "['\(selector)', \(element.selector.hasSuffix("::after"))]"
        }
        return """
            \(rootPixels.map { "document.documentElement.style.fontSize = '\($0)px';" } ?? "")
            const article = document.querySelector('article.message');
            article.insertAdjacentHTML('beforeend', '<div class="videos"><button type="button" class="video">Video</button></div>');
            const px = (selector, pseudo) => parseFloat(
                getComputedStyle(document.querySelector(selector), pseudo ? '::after' : null).fontSize);
            const sizes = [\(list.joined(separator: ", "))].map(([selector, pseudo]) => px(selector, pseudo));
            sizes.push(parseFloat(getComputedStyle(document.documentElement).fontSize));
            return JSON.stringify(sizes);
            """
    }

    /// `rootPixels` stands for a Dynamic Type size (the host stays at its default in a test): 14 is xSmall's body.
    private func sizes(percent: Int, rootPixels: Int?, token: Int) async -> [Double] {
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.textScale = TextScale(percent: percent)
        controller.show(floorDocument(token: token))
        guard await until({ recorder.ready == [token] }) else { return [] }
        let json = (try? await evaluate(probe(rootPixels: rootPixels), in: controller)) as? String ?? "[]"
        return (try? JSONDecoder().decode([Double].self, from: Data(json.utf8))) ?? []
    }

    /// Default Dynamic Type, and xSmall (a context's 100 % size is then under 11 px, which a floored parent must not leak into
    /// its children).
    private let roots: [Int?] = [nil, 14]

    /// The rule of `TextScale.pointSize`: below 100 % a size is at least `min(its size at 100 %, 11)`, and never above its size at
    /// 100 %. A text already under 11 px at 100 % keeps that size (no jump up to 11).
    @Test func at70PercentEveryTextHoldsTheFloorAndNeverGrows() async {
        for (index, root) in roots.enumerated() {
            let seen = await sizes(percent: 70, rootPixels: root, token: 10 + index)
            #expect(seen.count == elements.count + 1, "seen: \(seen)")
            guard seen.count == elements.count + 1 else { continue }
            let rootSize = seen[elements.count]
            for (element, size) in zip(elements, seen) {
                let unscaled = element.ratio * rootSize
                let label = "\(element.name) computes to \(size) px at 70 %, root \(rootSize)"
                #expect(size >= min(unscaled, 11) - 0.01, "\(label): under the floor")
                #expect(size <= unscaled + 0.01, "\(label): above its \(unscaled) px at 100 %")
            }
        }
    }

    @Test func at100AndAboveTheSizesAreTheUnscaledOnesTimesThePercentage() async {
        var token = 20
        for root in roots {
            for percent in [100, 130] {
                token += 1
                let seen = await sizes(percent: percent, rootPixels: root, token: token)
                guard seen.count == elements.count + 1 else {
                    Issue.record("seen: \(seen)")
                    continue
                }
                let rootSize = seen[elements.count], scale = Double(percent) / 100
                for (element, size) in zip(elements, seen) {
                    let expected = element.ratio * rootSize * scale
                    #expect(abs(size - expected) < 0.05, "\(element.name) at \(percent) %, root \(rootSize): \(size), expected \(expected)")
                }
            }
        }
    }

    /// #1468: legacy's `editedhfrlink` is 0.7em italic, right-aligned (`LinkItem.m:241`, `style-liste-light.css:465-473` @ 87fe0d1c).
    /// The note is 0.7 of the message text, never under the floor and never above the signature, sits at the right of the
    /// footer next to the bubble, and reads at 4.5:1 or more in light and dark.
    private func trailerProbe(rootPixels: Int?) -> String {
        """
        \(rootPixels.map { "document.documentElement.style.fontSize = '\($0)px';" } ?? "")
        const note = document.querySelector('.message .trailer p'), signature = document.querySelector('.message .signature');
        const style = getComputedStyle(note), background = getComputedStyle(document.body).backgroundColor;
        const lum = (c) => { const v = c.match(/[\\d.]+/g).slice(0, 3).map(Number).map(x => { x /= 255;
            return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4); });
            return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]; };
        const a = lum(style.color), b = lum(background);
        // The footer's content edge is the article's own side padding edge (where the header row ends, #1561).
        const edge = (f) => f.getBoundingClientRect().right - parseFloat(getComputedStyle(f).paddingRight);
        // Under Legacy the header spans the article (#1832): its content edge is its box minus its own side padding.
        const headerBox = document.querySelector('.message .header');
        const headerRight = headerBox.getBoundingClientRect().right - parseFloat(getComputedStyle(headerBox).paddingRight);
        const footer = { right: edge(document.querySelector('.message .trailer')) };
        const bubble = document.querySelector('.message .quoted-bubble').getBoundingClientRect();
        // The note's text itself (not its box) must never touch the pill, even when it wraps or the pill drops to its own line.
        const range = document.createRange(); range.selectNodeContents(note);
        const touches = [...range.getClientRects()].some((r) => r.left < bubble.right - 0.5 && r.right > bubble.left + 0.5
            && r.top < bubble.bottom - 0.5 && r.bottom > bubble.top + 0.5);
        // The second message has a note and no count: the note is against the footer's right edge (#1561).
        const lastFooter = { right: edge([...document.querySelectorAll('.message .trailer')].pop()) };
        const lastNote = [...document.querySelectorAll('.message .trailer p')].pop().getBoundingClientRect();
        return JSON.stringify([
            parseFloat(style.fontSize), parseFloat(getComputedStyle(signature).fontSize),
            style.textAlign === 'right' || style.textAlign === 'end' ? 1 : 0, style.fontStyle === 'italic' ? 1 : 0,
            (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05), !touches && note.scrollWidth <= note.clientWidth + 1 ? 1 : 0,
            Math.abs(footer.right - bubble.right), parseFloat(getComputedStyle(document.documentElement).fontSize),
            parseFloat(getComputedStyle(document.querySelector('.message .quoted-bubble')).fontSize),
            Math.abs(lastFooter.right - lastNote.right), Math.abs(headerRight - footer.right),
            parseFloat(getComputedStyle(document.querySelector('.message .quoted-bubble')).fontWeight),
            parseFloat(getComputedStyle(document.querySelector('.message .quoted-bubble')).borderTopWidth)]);
        """
    }

    @Test func editedNoteIsSmallRightAlignedAndReadable() async {
        var token = 60
        for dark in [false, true] {
            for root in roots + [53] {  // 53 px: the largest accessibility size, where the note wraps next to the pill
                for percent in [70, 100, 130, 200] {
                    token += 1
                    let (controller, recorder) = makeController(transport: imageTransport())
                    recorder.window?.overrideUserInterfaceStyle = dark ? .dark : .light
                    controller.textScale = TextScale(percent: percent)
                    controller.show(floorDocument(token: token))
                    guard await until({ recorder.ready == [token] }) else { Issue.record("not ready"); continue }
                    let json = (try? await evaluate(trailerProbe(rootPixels: root), in: controller)) as? String ?? "[]"
                    let seen = (try? JSONDecoder().decode([Double].self, from: Data(json.utf8))) ?? []
                    guard seen.count == 13 else { Issue.record("seen: \(json)"); continue }
                    let label = "dark \(dark), root \(seen[7]), \(percent) %: \(seen)"
                    let expected = min(seen[1], max(0.7 * Double(percent) / 100 * 15 / 17 * seen[7], 11))
                    #expect(abs(seen[0] - expected) < 0.05, "\(label): expected \(expected) px")
                    #expect(seen[0] <= seen[1] + 0.01, "\(label): larger than the signature")
                    #expect(seen[2] == 1, "\(label): not right-aligned")
                    #expect(seen[3] == 1, "\(label): not italic")
                    #expect(seen[4] >= 4.5, "\(label): contrast")
                    #expect(seen[5] == 1, "\(label): overlaps the pill")
                    #expect(seen[6] < 0.5, "\(label): the pill left the right edge of the footer")
                    #expect(seen[10] < 0.5, "\(label): the footer's right edge is not the header row's")
                    #expect(seen[9] < 0.5, "\(label): without a count the note is not against the right edge")
                    #expect(seen[8] <= seen[0] + 0.01, "\(label): the pill is larger than the note")
                    #expect(seen[8] >= min(seen[0], 11) - 0.01, "\(label): the pill is under the 11 px floor")
                    if seen[0] > 11.5 {
                        #expect(seen[8] < seen[0] - 0.1, "\(label): above the floor the pill is not smaller than the note")
                    }
                    // Operator, 2026-12-01: the pill was too present. Regular weight and a hairline border keep it quieter than the note.
                    #expect(seen[11] <= 400, "\(label): the pill text is bold")
                    #expect(seen[12] <= 1, "\(label): the pill border is thicker than 1 px")
                }
            }
        }
    }
}
