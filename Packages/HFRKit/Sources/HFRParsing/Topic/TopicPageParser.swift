// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import SwiftSoup

/// One topic page read from a single parsed document (#1497): the page facts, the message blocks, their action links and
/// the poll, where the four parsers each tokenised the whole HTML on their own.
public struct TopicPageParse: Sendable {
    /// Page-level data (`TopicPageMetadataParser`).
    public let metadata: TopicPageMetadata
    /// Message blocks in page order (`MessageBlockParser.blocks(in:)`).
    public let blocks: [MessageBlock]
    /// One action set per block, in the blocks' order (`MessageActionsParser`); empty when `readsActions` was false.
    public let actions: [MessageActions]
    /// The page's poll when it has one and `PollParser` reads it; nil otherwise (an unreadable poll never fails the page).
    public let poll: Poll?
}

/// Reads a topic page with one `Document`: `TopicPageMetadataParser`, `MessageBlockParser`, `MessageActionsParser` and
/// `PollParser`, byte for byte what they give called one by one on the same HTML (tests pin it on every capture).
public enum TopicPageParser {
    /// - Parameters:
    ///   - html: the page, decoded as UTF-8.
    ///   - pageURL: the page's final URL, as for `TopicPageMetadataParser.parse(html:pageURL:)`.
    ///   - readsActions: false when the caller needs no action link (the post filter): the toolbars are then not read.
    ///   - readsPoll: false when the caller needs no poll; the poll is read only when the page has one.
    /// - Throws: the first failure of the metadata or the block parser, as the separate calls throw it.
    public static func parse(
        html: String, pageURL: String, readsActions: Bool = true, readsPoll: Bool = true
    ) throws(ParsingError) -> TopicPageParse {
        let document = try HTMLDocumentLoader.document(from: html)
        let metadata = TopicPageMetadataParser.parse(document: document, pageURL: pageURL)
        let extracted = try MessageBlockParser.extract(from: document)
        return TopicPageParse(
            metadata: metadata,
            blocks: extracted.map(\.block),
            actions: readsActions ? extracted.map { MessageActionsParser.actions(of: $0) } : [],
            poll: readsPoll && metadata.hasPoll ? try? PollParser.poll(in: document) : nil
        )
    }
}
