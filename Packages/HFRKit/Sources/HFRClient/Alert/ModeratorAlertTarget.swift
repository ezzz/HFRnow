// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

/// The message an alert link names, read from its parameters, never from a substring (LOT-031's alert link).
public struct ModeratorAlertTarget: Sendable, Hashable {
    /// The forum topic of the message.
    public let topic: TopicID
    /// The message's `numreponse`.
    public let numreponse: Int

    /// Nil unless `link` is an `https` page of the forum (LESSONS 37, 43) whose path is exactly `/user/modo.php`, with
    /// `config=hfr.inc` and a single forum `cat`, `post` and `numreponse`, as on `R21` and `R46`. A private conversation
    /// has no alert link (`RA1`-`RA4`), so `cat=prive` is refused.
    init?(_ link: URL) {
        guard
            ForumOrigin.isForumPage(link),
            let components = URLComponents(url: link, resolvingAgainstBaseURL: false),
            components.percentEncodedPath == Self.path,
            let items = components.queryItems,
            QueryParameter.single("config", in: items) == "hfr.inc",
            case .forum(let category)? = QueryParameter.single("cat", in: items).flatMap(CategoryID.init(queryValue:)), category > 0,
            let post = QueryParameter.single("post", in: items).flatMap(PositiveInteger.parse),
            let numreponse = QueryParameter.single("numreponse", in: items).flatMap(PositiveInteger.parse)
        else { return nil }
        self.topic = TopicID(category: .forum(category), topic: post)
        self.numreponse = numreponse
    }

    /// Path of the alert page and of its form's action (`R46`).
    static let path = "/user/modo.php"
}
