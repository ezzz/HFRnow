import Foundation
import HFRModels
@testable import SwiftHFR
import Testing
import UIKit

/// #1439 in the real reader: at the accessibility Dynamic Type sizes the message text started about 40 % of an iPhone's width
/// from the edge (the article padding plus a 42/17 rem indent, both following the
/// body size; 52 px at the default size since #1678). Past the largest
/// non-accessibility size (body 23 px) the modern text is now stacked under the header, at the edge, and the side padding stays at
/// its 23 px body value (10/17 of 23 px) times the in-app text size
/// (legacy's whole inset is a fixed 52 px, `MessagesView.swift:1827` @ 87fe0d1c); up to 23 px the
/// page is unchanged. The page's body size is set the way `-apple-system-body` sets it, on `<html>`; the in-app size through
/// `--text-scale`, as `ReaderWebController` sets it.
@MainActor
@Suite(.serialized)
struct ReaderAccessibilitySizeWebTests: ReaderWebTesting {
    private func document(token: Int, style: ThemeStyle, blocked: Bool) -> ReaderDocument {
        let message = ReaderMessage(
            numreponse: 1, author: blocked ? "Troll" : "auteur", isDeleted: false, isContinuation: false, avatarURL: nil,
            dateText: "27-10-2026 10:00:00", editNote: nil, quotedByCount: nil,
            content: MessageContent(html: "<p>Ce topic a pour but de référencer les topics uniques</p>", signatureHTML: "<br />signature")
        )
        let page = ReaderPage(topicID: readerTopic, title: "Titre", currentPage: 1, maxPage: 1, messages: [message])
        let policy = blocked ? VisibilityPolicy(blocklist: ["Troll"]) : .none
        let options = ReaderRenderOptions(showsSignatures: true, style: style, visibility: policy)
        return ReaderDocument(
            token: token, html: TopicHTMLBuilder.document(for: page, token: token, options: options), anchor: nil,
            keepsScrollPosition: false
        )
    }

    /// [message text left minus article left, signature text left minus message text left] with `<html>` at `bodySize` px and the
    /// in-app size `scale`; a blocklisted message is opened first.
    private func measure(
        bodySize: Int, scale: Double = 1, style: ThemeStyle = .modern, blocked: Bool = false, token: Int
    ) async -> [Double] {
        let (controller, recorder) = makeController(transport: imageTransport())
        controller.show(document(token: token, style: style, blocked: blocked))
        guard await until({ recorder.ready == [token] }) else { return [] }
        let probe = """
            const root = document.documentElement;
            root.style.fontSize = '\(bodySize)px';
            root.style.setProperty('--text-scale', '\(scale)');
            document.querySelectorAll('details').forEach((d) => { d.open = true; });
            const content = document.querySelector('.content'), cs = getComputedStyle(content);
            const textLeft = content.getBoundingClientRect().left + parseFloat(cs.paddingLeft) + parseFloat(cs.borderLeftWidth);
            const sig = document.querySelector('.signature'), ss = getComputedStyle(sig);
            const sigLeft = sig.getBoundingClientRect().left + parseFloat(ss.borderLeftWidth) + parseFloat(ss.paddingLeft);
            const article = document.querySelector('article.message').getBoundingClientRect().left;
            return JSON.stringify([textLeft - article, sigLeft - textLeft]);
            """
        let json = (try? await evaluate(probe, in: controller)) as? String ?? "[]"
        return (try? JSONDecoder().decode([Double].self, from: Data(json.utf8))) ?? []
    }

    /// The edge at the accessibility sizes: legacy's 10 px at the largest standard body (23 px over 17), no longer growing.
    private static let cappedEdge = 10.0 / 17.0 * 23.0

    private func expectStart(_ seen: [Double], at expected: Double, signatureAligned: Bool = true) {
        #expect(seen.count == 2, "seen: \(seen)")
        guard seen.count == 2 else { return }
        #expect(abs(seen[0] - expected) < 0.5, "the text starts \(seen[0]) px from the article's edge, \(expected) expected")
        if signatureAligned { #expect(abs(seen[1]) < 0.5, "the signature text is \(seen[1]) px from the message text's left") }
    }

    /// Accessibility-XL (`accessibility-extra-large`, body 40 px): the modern text starts at the 23 px padding, under the header,
    /// not at 148 px; the signature keeps the text's inset.
    @Test func theModernTextIsStackedAtTheEdgeAtTheAccessibilitySizes() async {
        expectStart(await measure(bodySize: 40, token: 1), at: Self.cappedEdge)
    }

    @Test func theClassicPaddingStopsGrowingAtTheAccessibilitySizes() async {
        expectStart(await measure(bodySize: 40, style: .classic, token: 2), at: Self.cappedEdge)
    }

    /// The in-app text size still scales the capped padding (130 %: 29.9 px).
    @Test func theCappedPaddingFollowsTheInAppTextSize() async {
        expectStart(await measure(bodySize: 40, scale: 1.3, token: 3), at: 1.3 * Self.cappedEdge)
    }

    /// An opened blocklisted message: its text and summary had their own 1em (40 px) margins; they stop at the same 23 px.
    @Test func anOpenedBlocklistedMessageStopsAtTheSamePadding() async {
        expectStart(await measure(bodySize: 40, blocked: true, token: 4), at: Self.cappedEdge, signatureAligned: false)
    }

    /// Guard: the default size (body 17 px) and the largest non-accessibility one (23 px) keep legacy's 10 px edge plus a 42 px indent (52 px),
    /// scaled by the body over 17 px, at 100 % and 130 %.
    @Test(arguments: [17, 23], [1.0, 1.3])
    func theModernIndentIsUnchangedUpToTheLargestStandardSize(bodySize: Int, scale: Double) async {
        let token = 10 + bodySize + Int(scale * 10)
        expectStart(await measure(bodySize: bodySize, scale: scale, token: token), at: Double(bodySize) * 52 / 17 * scale)
    }
}
