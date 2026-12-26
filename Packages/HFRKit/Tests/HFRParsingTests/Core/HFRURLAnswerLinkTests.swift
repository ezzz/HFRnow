// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRParsing

/// #1658: a topic with no sub-category gets a rewritten answer link that names its forum by slug, not `cat` and `post`.
@Suite("Answer link names the page's topic")
struct HFRURLAnswerLinkTests {
    private static let unique = TopicID(category: .forum(25), topic: 1711)
    private static let page513 = "https://forum.hardware.fr/hfr/apple/unique-forum-released-sujet_1711_513.htm"
    private static let rewritten = "https://forum.hardware.fr/hfr/apple/repondre-1711-513.htm#formulaire"

    @Test("R1658a: the last page of an open topic without sub-category gives a rewritten link naming its topic")
    func capturedRewrittenLink() throws {
        let page = try TopicPageMetadataParser.parse(
            html: Fixture.capture("R1658a-topic-no-subcat-last-page-logged-in"), pageURL: Self.page513)
        #expect(page.topicID == Self.unique)
        #expect(page.answerFormFields["subcat"] == "0")
        let link = try #require(page.answerFormURL).absoluteString
        #expect(link == Self.rewritten)
        // The `cat`/`post` reading finds no topic in it: the reader took that for a link to another topic (#1658).
        #expect(HFRURL.topicID(in: link) == nil)
        #expect(HFRURL.answerLink(link, names: Self.unique, servedAt: Self.page513))
    }

    @Test("R298b: the first page of the same topic, captured a month earlier, has the same shape")
    func firstPageRewrittenLink() throws {
        let url = "https://forum.hardware.fr/hfr/apple/unique-forum-released-sujet_1711_1.htm"
        let page = try TopicPageMetadataParser.parse(html: Fixture.capture("R298b-topic-id-form-1711-logged-in"), pageURL: url)
        let link = try #require(page.answerFormURL).absoluteString
        #expect(HFRURL.answerLink(link, names: Self.unique, servedAt: url))
    }

    @Test("a message.php link is read by its cat and post, whatever the page URL")
    func queryLink() {
        let link = "https://forum.hardware.fr/message.php?config=hfr.inc&cat=13&post=6510&page=30&p=1&subcat=430"
        let topic = TopicID(category: .forum(13), topic: 6510)
        #expect(HFRURL.answerLink(link, names: topic, servedAt: nil))
        #expect(!HFRURL.answerLink(link, names: TopicID(category: .forum(13), topic: 6511), servedAt: nil))
        #expect(!HFRURL.answerLink(link, names: TopicID(category: .forum(25), topic: 6510), servedAt: nil))
    }

    @Test("a rewritten link of another topic or forum, with a query, or on a page not at its canonical path names no topic",
          arguments: [
              ("https://forum.hardware.fr/hfr/apple/repondre-1712-513.htm#formulaire", page513),
              ("https://forum.hardware.fr/hfr/Discussions/repondre-1711-513.htm#formulaire", page513),
              ("https://forum.hardware.fr/hfr/apple/repondre-01711-513.htm", page513),
              ("https://forum.hardware.fr/hfr/apple/x/repondre-1711-513.htm", page513),
              ("https://forum.hardware.fr/hfr/apple/citer-1711-938808-513-8.htm", page513),
              (rewritten, "https://forum.hardware.fr/forum2.php?config=hfr.inc&cat=25&post=1711&page=513"),
              (rewritten, "https://forum.hardware.fr/hfr/apple/autre-sujet_1712_1.htm"),
              (rewritten, "https://forum.hardware.fr/hfr/Discussions/unique-forum-released-sujet_1711_513.htm"),
              // A query names no topic the rewritten path can vouch for: `cat` and `post` there are not read, so refused.
              ("https://forum.hardware.fr/hfr/apple/repondre-1711-513.htm?cat=13#formulaire", page513),
              ("https://forum.hardware.fr/hfr/apple/repondre-1711-513.htm?post=9999", page513),
              ("https://forum.hardware.fr/hfr/apple/repondre-1711-513.htm?config=hfr.inc", page513)
          ])
    func refusedRewrittenLink(_ link: String, _ pageURL: String) {
        #expect(!HFRURL.answerLink(link, names: Self.unique, servedAt: pageURL))
    }

    @Test("no page URL: a rewritten link names no topic")
    func noPageURL() {
        #expect(!HFRURL.answerLink(Self.rewritten, names: Self.unique, servedAt: nil))
    }

    // MARK: - Quote link (#1661)

    @Test("R1658a: every message's quote link is the rewritten citer link, and each names the page's topic and its own message")
    func capturedQuoteLinks() throws {
        let html = try Fixture.capture("R1658a-topic-no-subcat-last-page-logged-in")
        let actions = try MessageActionsParser.actions(in: html)
        #expect(actions.count == 9)
        for message in actions {
            let link = try #require(message.quoteURL).absoluteString
            let token = try #require(message.quoteSelection)
            #expect(link.hasPrefix("https://forum.hardware.fr/hfr/apple/citer-1711-\(token.numreponse)-513-"))
            #expect(HFRURL.rewrittenQuoteLink(link, numreponse: token.numreponse, servedAt: Self.page513))
            // Another message's number, or no page to compare the forum with, names nothing.
            #expect(!HFRURL.rewrittenQuoteLink(link, numreponse: token.numreponse + 1, servedAt: Self.page513))
            #expect(!HFRURL.rewrittenQuoteLink(link, numreponse: token.numreponse, servedAt: nil))
        }
    }

    @Test("a rewritten quote link of another topic or forum, with a query, or of another shape names no page message",
          arguments: [
              "https://forum.hardware.fr/hfr/apple/citer-1712-938726-513-0.htm#formulaire",
              "https://forum.hardware.fr/hfr/Discussions/citer-1711-938726-513-0.htm#formulaire",
              "https://forum.hardware.fr/hfr/apple/citer-01711-938726-513-0.htm",
              "https://forum.hardware.fr/hfr/apple/x/citer-1711-938726-513-0.htm",
              "https://forum.hardware.fr/hfr/apple/citer-1711-938726-513-0.htm?cat=13",
              "https://forum.hardware.fr/hfr/apple/citer-1711-0-513-0.htm",
              "https://forum.hardware.fr/hfr/apple/repondre-1711-513.htm#formulaire"
          ])
    func refusedRewrittenQuoteLink(_ link: String) {
        #expect(!HFRURL.rewrittenQuoteLink(link, numreponse: 938_726, servedAt: Self.page513))
    }
}
