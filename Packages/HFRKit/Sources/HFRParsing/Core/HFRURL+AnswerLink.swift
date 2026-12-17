// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

extension HFRURL {
    /// Whether the answer link of a page (`#repondre_form`'s link) names `topic`, the topic of the page served at `pageURL`.
    ///
    /// HFR writes it in two shapes (#1658): `message.php?…&cat=<cat>&post=<post>…` on a topic with a sub-category or a
    /// private conversation (`R61d`, `R298d`), and the rewritten `/hfr/<forum>/repondre-<post>-<page>.htm` on a topic with
    /// none (`subcat=0` in its `hop` form: `R298b`, `R1658a`), which names the forum by its slug, not its number. The
    /// rewritten link names `topic` when its number is the topic's and its forum is the one of the canonical path the page
    /// was served at (`/hfr/<forum>/…-sujet_<post>_<page>.htm`, of the same topic); HFR writes it with no query (`R1658a`), so a
    /// rewritten link with one (`?cat=13`) is refused rather than half read. Legacy follows the link without any
    /// check (`ObjCTopicPageWorker.m:164-165`, `MessagesView.swift:4252-4261` @ `87fe0d1c`); a link of another shape, of
    /// another topic or forum, or a page not served at its canonical path, names no topic here.
    public static func answerLink(_ link: String, names topic: TopicID, servedAt pageURL: String?) -> Bool {
        if let named = topicID(in: link) { return named == topic }
        guard
            let linkURL = URL(string: decodingAmpersands(link)), linkURL.query(percentEncoded: true) == nil,
            let rewritten = linkURL.path(percentEncoded: true).wholeMatch(of: rewrittenAnswerPattern),
            positiveInteger(rewritten.output.2) == topic.topic,
            let pageURL, let pagePath = URL(string: decodingAmpersands(pageURL))?.path(percentEncoded: true),
            CanonicalTopicPath(path: pagePath)?.topic == topic.topic,
            let pageForum = pagePath.firstMatch(of: forumSegmentPattern)
        else { return false }
        return pageForum.output.1 == rewritten.output.1
    }

    /// Whether the quote link of one message of the page served at `pageURL` is the rewritten
    /// `/hfr/<forum>/citer-<post>-<numreponse>-<page>-<i>.htm` HFR prints on a topic with no sub-category (#1661, `R1658a`:
    /// there is no `message.php`, `cat` or `post`). It is the page's own when its topic number is the one of the canonical path
    /// the page was served at, its forum slug the one of that path, it has no query, and, when the message's selection token
    /// is known, its message number is the token's. A `message.php` link is read by `QuoteFlow`, not here. Legacy follows the
    /// link without any check (`ObjCMessageActionsBuilder.m:31` @ `87fe0d1c`).
    public static func rewrittenQuoteLink(_ link: String, numreponse: Int?, servedAt pageURL: String?) -> Bool {
        guard
            let rewritten = rewrittenQuote(link, numreponse: numreponse),
            let pageURL, let pagePath = URL(string: decodingAmpersands(pageURL))?.path(percentEncoded: true),
            CanonicalTopicPath(path: pagePath)?.topic == rewritten.topic,
            let pageForum = pagePath.firstMatch(of: forumSegmentPattern)
        else { return false }
        return pageForum.output.1 == rewritten.forum
    }

    /// Whether `link` has the rewritten quote shape of one message, whatever page it is read on: no query, positive numbers,
    /// and `numreponse` when known (the parser's check, which has no page URL; `rewrittenQuoteLink` is the strict one).
    static func hasRewrittenQuoteShape(_ link: String, numreponse: Int?) -> Bool {
        rewrittenQuote(link, numreponse: numreponse) != nil
    }

    private static func rewrittenQuote(_ link: String, numreponse: Int?) -> (forum: Substring, topic: Int)? {
        guard
            let linkURL = URL(string: decodingAmpersands(link)), linkURL.query(percentEncoded: true) == nil,
            let match = linkURL.path(percentEncoded: true).wholeMatch(of: rewrittenQuotePattern),
            let topic = positiveInteger(match.output.2), let message = positiveInteger(match.output.3),
            numreponse == nil || numreponse == message
        else { return nil }
        return (match.output.1, topic)
    }

    // `Regex` is not `Sendable`; these literals capture only `Substring`s and are compiled once by the runtime.
    /// `/hfr/<forum>/repondre-<post>-<page>.htm` (`R298b`, `R1658a`).
    nonisolated(unsafe) private static let rewrittenAnswerPattern = /\/hfr\/([^\/]+)\/repondre-([1-9][0-9]*)-[0-9]+\.htm/
    /// `/hfr/<forum>/citer-<post>-<numreponse>-<page>-<index>.htm` (`R1658a`).
    nonisolated(unsafe) private static let rewrittenQuotePattern =
        /\/hfr\/([^\/]+)\/citer-([1-9][0-9]*)-([1-9][0-9]*)-[0-9]+-[0-9]+\.htm/
    /// The forum segment that opens a canonical path.
    nonisolated(unsafe) private static let forumSegmentPattern = /^\/hfr\/([^\/]+)\//
}
