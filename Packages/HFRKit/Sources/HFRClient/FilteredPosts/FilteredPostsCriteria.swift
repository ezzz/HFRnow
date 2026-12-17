// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import HFRModels
import HFRParsing

/// Which messages of a topic the post filter keeps (legacy "Filtrer les posts", `ParseMessagesOperation.m:176-347`).
///
/// A message is kept when any rule holds:
/// - it was quoted at least `minimumQuoteCount` times (HFR's own "Message cité N fois" trailer, `quotedByCount`);
/// - its author is the account's `pseudo`, read as the URL-encoded account key (raw and decoded, `:183-186`);
/// - one of its quotes, at any depth, cites `pseudo` (LOT-032 authors, legacy rule `:198-206`);
/// - its content mentions `pseudo`, as text anywhere in the content HTML, case-insensitive (`:327-331`);
/// - `includesAllowlist` is on and its author is in `allowlist` (`:187-189`).
/// Pseudos compare like `HFRText.pseudoComparisonKey` (`PseudoKey`: every format character such as U+200B removed, trimmed, lower-cased).
public struct FilteredPostsCriteria: Sendable, Hashable {
    /// Legacy's default and floor: a stored value of 0 or less reads as 3 (`ParseMessagesOperation.m:340-343`).
    public static let defaultMinimumQuoteCount = 3

    /// How many times a message must have been quoted to be kept; 0 or less means the default, 3.
    public var minimumQuoteCount: Int
    /// The account's pseudo; nil (or blank) turns off the rules about the account (own posts, quotes, mentions).
    public var pseudo: String?
    /// Pseudos whose messages are kept when `includesAllowlist` is on: the app's allowlist minus its blocklist (legacy's
    /// `isWL:` refused a blocklisted pseudo, `BlackList.m:119-122`).
    public var allowlist: [String]
    /// Keeps the messages of allowlisted authors (legacy setting `filter_posts_quotes` containing `wl`, on by default).
    public var includesAllowlist: Bool

    /// Creates criteria; the defaults are legacy's (`HFRplusAppDelegate.m:108-114`).
    public init(
        minimumQuoteCount: Int = defaultMinimumQuoteCount, pseudo: String? = nil, allowlist: [String] = [],
        includesAllowlist: Bool = true
    ) {
        self.minimumQuoteCount = minimumQuoteCount
        self.pseudo = pseudo
        self.allowlist = allowlist
        self.includesAllowlist = includesAllowlist
    }

    /// The quote count actually required.
    public var effectiveMinimumQuoteCount: Int {
        minimumQuoteCount > 0 ? minimumQuoteCount : Self.defaultMinimumQuoteCount
    }

    /// True when `block`, whose quotes are `quotes`, is kept.
    public func keeps(_ block: MessageBlock, quotes: [MessageQuote]) -> Bool {
        if let count = block.quotedByCount, count >= effectiveMinimumQuoteCount { return true }
        let author = HFRText.pseudoComparisonKey(block.author)
        if includesAllowlist, allowlist.contains(where: { HFRText.pseudoComparisonKey($0) == author }) { return true }
        // `pseudo` is the account key, the URL-encoded `md_user`: compare its raw and decoded forms (#1293).
        let own = Set(HFRText.accountKeyForms(of: pseudo ?? "").map(HFRText.pseudoComparisonKey).filter { !$0.isEmpty })
        guard !own.isEmpty else { return false }
        if own.contains(author) { return true }
        if quotes.contains(where: { $0.author.map(HFRText.pseudoComparisonKey).map(own.contains) ?? false }) { return true }
        let content = block.contentHTML.lowercased()
        return own.contains { content.contains($0) }
    }
}
