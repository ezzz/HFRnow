// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

/// Topic number and page read from a canonical topic URL such as `.../hfr-android-sujet_148745_3.htm`.
///
/// The canonical path is the final URL of `forum2.php` (HFR-PROTOCOL R5); it may carry a sub-category segment, so only
/// the `sujet_<post>_<page>.htm` tail is read, after a `-` (slug separator) or at the start of the name.
public struct TopicPageLocation: Sendable, Equatable {
    /// Topic number (the `post` parameter).
    public let topic: Int
    /// Page number, starting at 1.
    public let page: Int

    /// Creates a location.
    public init(topic: Int, page: Int) {
        self.topic = topic
        self.page = page
    }

    /// Reads the location from a canonical topic URL; nil for any other shape (for example `forum2.php`).
    ///
    /// Looser than `CanonicalTopicPath` on purpose: it reads the final URL of a page HFR already served, not a link to follow,
    /// so the slug may be absent (`sujet_5_2.htm`, pinned by `PageFetcherTests`) and the path outside `/hfr/` is not checked.
    /// The numbers are read like every other (`PositiveInteger`: ASCII digits, topic and page at least 1; topic 0 no longer
    /// passes, and the ASCII rule is now stated rather than left to `Int(_:)`, #1552).
    public init?(url: URL) {
        let name = url.lastPathComponent
        guard let match = name.firstMatch(of: /(?:^|-)sujet_([0-9]+)_([0-9]+)\.htm$/),
              let topic = PositiveInteger.parse(match.1), let page = PositiveInteger.parse(match.2) else { return nil }
        self.init(topic: topic, page: page)
    }
}
