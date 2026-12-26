// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation

/// The topic and page read from a canonical topic URL `/hfr/<forum>[/<sub-category>]/<slug>-sujet_<topic>_<page>.htm`
/// (HFR-PROTOCOL R5), the one parser of that path (#1552).
///
/// The path is read as HFR writes it (`sujet` and `.htm` in lower case, as in every capture), with ASCII digits and no leading
/// zero, a topic and a page of at least 1; a path without a slug, with two sub-categories, not under `/hfr/` or with anything
/// after `.htm` is not canonical.
public struct CanonicalTopicPath: Sendable, Hashable {
    /// Topic number inside its category (the `post` query parameter of `forum2.php`).
    public var topic: Int
    /// One-based page number.
    public var page: Int

    /// Creates a canonical topic location.
    public init(topic: Int, page: Int) {
        self.topic = topic
        self.page = page
    }

    /// Reads a whole URL path; nil when it is not canonical.
    public init?(path: String) {
        guard let parsed = Self.parse(path) else { return nil }
        self = parsed.location
    }

    /// The path of `path` up to and including `sujet_<topic>` (the page and `.htm` dropped), as written; nil when `path` is not
    /// canonical. A new page of the topic is `stem + "_<page>.htm"`.
    public static func stem(ofPath path: String) -> String? {
        parse(path)?.stem
    }

    private static func parse(_ path: String) -> (stem: String, location: Self)? {
        guard let match = path.wholeMatch(of: pattern),
              let topic = PositiveInteger.parse(match.output.2), let page = PositiveInteger.parse(match.output.3) else { return nil }
        return (String(match.output.1), Self(topic: topic, page: page))
    }

    // `Regex` is not `Sendable`; this literal captures only `Substring`s and is compiled once by the runtime. The number
    // may not start with a zero (`sujet_01711` is not how HFR writes topic 1711).
    nonisolated(unsafe) private static let pattern =
        /(\/hfr\/[^\/]+\/(?:[^\/]+\/)?[^\/]+-sujet_([1-9][0-9]*))_([0-9]+)\.htm/
}
