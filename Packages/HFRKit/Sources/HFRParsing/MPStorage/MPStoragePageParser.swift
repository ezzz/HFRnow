// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import HFRModels
import SwiftSoup

/// Finds the MPStorage thread on the private messages list and reads the JSON document of its first message.
///
/// Port of the parsing half of `MPStorage.m` at `2440d79`: `findStorageMPFromPage:` (`:692-736`) and `parseMPStorage:`
/// (`:835-903`). The page walk, the GET URLs and the writes are LOT-052's; differences from legacy are in
/// `docs/lots/LOT-038-mpstorage-page.md`.
public enum MPStoragePageParser {
    /// Looks for the storage thread on one page of the private messages list.
    /// - Parameters:
    ///   - html: The page as served.
    ///   - pageURL: The URL the page was served from, as for `PrivateMessageListParser.parse`.
    /// - Throws: `PrivateMessageListParser`'s failures (login wall, maintenance, not the MP list).
    public static func findThread(in html: String, pageURL: String) throws(ListPageFailure) -> MPStorageThreadSearch {
        let page = try PrivateMessageListParser.parse(html, pageURL: pageURL)
        // Legacy takes the first matching row (`:710-724`). Every matching row is returned instead, in order: another member
        // can send an MP with this subject (#1200 P1), so the first row is not always the account's thread. A row without a
        // readable `post` is skipped, as legacy's loop did.
        let candidates = page.threads.filter { isStorageSubject($0.summary.title) }.compactMap { $0.summary.topicID?.topic }
        return MPStorageThreadSearch(candidates: candidates, navigation: page.navigation)
    }

    /// Reads the storage thread's first page: the first message's `numreponse` and its JSON document.
    /// - Throws: `MPStoragePageError`; the "not addressed" notice is a result, not an error.
    public static func readDocument(in html: String) throws(MPStoragePageError) -> MPStorageThreadPage {
        guard case .message(let first) = try firstMessage(in: html) else { return .notAddressed }
        // Legacy reads the first `<p>` of the message cell (`:882`); the content element holds the same one.
        guard let paragraph = try? first.content.getElementsByTag("p").first() else { throw .missingParagraph }
        // The page prints U+00A0 where HFR adds non-breaking spaces; legacy removed them all (`:883`).
        let text = paragraph.rawText.replacing("\u{00A0}", with: "")
        do {
            let decoded = try MPStorageCodec.decode(text)
            return .storage(MPStorageMessage(numreponse: first.block.numreponse, text: text, document: decoded))
        } catch {
            throw .invalidDocument
        }
    }

    /// Locates the storage message on the thread's first page without reading its text: its `numreponse` and the edit
    /// link of its toolbar (LOT-031). For a writer that reads the document from the edit form (LOT-052), so a document
    /// HFR renders differently from its stored text still has a location.
    /// - Throws: the `MPStoragePageError` cases of `readDocument` before the paragraph (`unreadablePage`, `noMessage`,
    ///   `notFirstPage`, `notStorageThread`); the "not addressed" notice is a result.
    public static func locateMessage(in html: String) throws(MPStoragePageError) -> MPStorageMessageLocation {
        guard case .message(let first) = try firstMessage(in: html) else { return .notAddressed }
        let actions = MessageActionsParser.actions(of: first)
        return .message(numreponse: first.block.numreponse, editURL: actions.editURL)
    }

    private enum FirstMessage {
        case message(ExtractedMessageBlock)
        case notAddressed
    }

    /// The checks both readers share: a page of messages, its first block not a continuation, the storage subject.
    private static func firstMessage(in html: String) throws(MPStoragePageError) -> FirstMessage {
        let document: Document
        let blocks: [ExtractedMessageBlock]
        do throws(ParsingError) {
            document = try HTMLDocumentLoader.document(from: html)
            let extraction = try MessageBlockParser.extraction(from: document)
            // The document is the thread's first message, and it is edited in place: when that block cannot be read, the
            // next one must never pass for it (#1186).
            if let failure = extraction.leadingFailure { throw failure }
            blocks = extraction.blocks
        } catch {
            throw .unreadablePage(error)
        }
        guard let body = document.body() else { throw .unreadablePage(.malformedDocument) }
        guard let first = blocks.first else {
            // Legacy searched the whole page for "destiné" (`:837`); only a page without messages is read that way here,
            // so a stored text holding the word cannot pass for the notice.
            let notice = body.firstDescendant(matching: .classToken("hop"))?.rawText ?? ""
            if notice.contains(notAddressedWord) { return .notAddressed }
            throw .noMessage
        }
        guard !first.block.isContinuation else { throw .notFirstPage }
        // Legacy trusted the cached `post` (`:878`); the subject check keeps another thread's message from being read
        // as the document, and later edited in its place.
        guard TopicPageMetadataParser.title(in: body) == MPStorageDocument.subject else { throw .notStorageThread }
        return .message(first)
    }

    /// Word of HFR's "Ce message ne vous est pas destiné, désolé" notice (`RA5`), the one legacy looks for.
    static let notAddressedWord = "destiné"

    /// Whether a list row carries the MPStorage subject: a candidate for the account's thread, not proof (#1200 P1).
    ///
    /// Legacy compares the whole title cell with the subject, with or without the `[non lu] ` prefix (`:713`);
    /// `PrivateMessageListParser` already removes the prefix when HFR prints it as its marker.
    public static func isStorageSubject(_ title: String) -> Bool {
        title == MPStorageDocument.subject || title == "[non lu] \(MPStorageDocument.subject)"
    }
}

extension PrivateMessageListPage {
    /// The page as the member should see it: without the account's MPStorage thread, a technical store and not a conversation
    /// (#1074).
    ///
    /// A subject alone proves nothing, since any member can send an MP with it (#1200 P1). A storage-subject row is removed
    /// when it is the thread the storage sync located (`storagePost`, whose first message is the account's own), or a
    /// one-to-one thread with the storage recipient: the account's storage threads are MPs to `recipient`, and their row
    /// names it as the interlocutor (`R13u1`, `R13u1b`, `R333b` rows 1 and 16, under the files' alias; HFR-PROTOCOL §6c
    /// LOT-038), so they stay hidden before the sync located one. Another member's MP with the subject names that member
    /// and stays visible, so it can be read, answered or deleted. Display and unread counts use this; the storage flows
    /// parse the list themselves.
    public func hidingStorageThread(
        post storagePost: Int?, recipient: String = MPStorageDocument.recipient
    ) -> PrivateMessageListPage {
        let recipientKey = HFRText.pseudoComparisonKey(recipient)
        var page = self
        page.threads.removeAll { thread in
            guard MPStoragePageParser.isStorageSubject(thread.summary.title) else { return false }
            if let storagePost, thread.summary.topicID?.topic == storagePost { return true }
            return !thread.isGroup && thread.interlocutors.map(HFRText.pseudoComparisonKey) == [recipientKey]
        }
        return page
    }
}
