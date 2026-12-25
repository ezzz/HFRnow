// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

/// A write link (`addflag.php`, `delflag.php`, and `nonlu.php` of a private conversation) recognised by its parsed path
/// and parameters, never by a substring.
///
/// The link is followed with the account's cookies, so it must be an `https` page of the forum (LESSONS 37, 43) whose
/// path is exactly the write's, with `config=hfr.inc`, a single `cat` and `post`, as on `R21`, `P03a` and `P03d`. The
/// `cat` is a forum for the flag writes and `prive` for `nonlu.php` (`W18`).
struct FlagLink: Equatable {
    /// The link to request, without its fragment.
    let url: URL
    /// The topic named by `cat` and `post`.
    let topic: TopicID

    /// Nil when `link` is not a link of the write whose path is `path`, on a forum topic or, for `privateThread`, on a
    /// private conversation (`cat=prive`, `W18`).
    init?(_ link: URL, path: String, privateThread: Bool = false) {
        guard
            ForumOrigin.isForumPage(link),
            var components = URLComponents(url: link, resolvingAgainstBaseURL: false),
            components.percentEncodedPath == path,
            let items = components.queryItems,
            QueryParameter.single("config", in: items) == "hfr.inc",
            let category = QueryParameter.single("cat", in: items).flatMap(CategoryID.init(queryValue:)),
            Self.accepts(category, privateThread: privateThread),
            let post = QueryParameter.single("post", in: items).flatMap(PositiveInteger.parse)
        else { return nil }
        components.fragment = nil
        guard let url = components.url else { return nil }
        self.url = url
        self.topic = TopicID(category: category, topic: post)
    }

    private static func accepts(_ category: CategoryID, privateThread: Bool) -> Bool {
        switch category {
        case .forum(let number): !privateThread && number > 0
        case .privateMessages: privateThread
        }
    }
}
