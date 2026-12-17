// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
import HFRParsing

/// The bodies and answers of `TopicFlagFlow`'s writes: kept apart from the flow for SwiftLint's type body length.
extension TopicFlagFlow {
    /// Legacy's body, fields in its order (`FavoritesTableViewController.m:1846-1858`): one topic at index 0, the list's
    /// end marker at index 1, as the favourites form writes it for a one-row list (`P03c`).
    static func removalBody(topic: Int, category: Int, token: String) -> FormBody {
        FormBody([
            ("hash_check", token),
            ("topic1", "-1"),
            ("topic_statusno1", "-1"),
            ("action_reaction", "message_forum_delflags"),
            ("type_page", "forum1f"),
            ("topic0", String(topic)),
            ("valuecat0", String(category)),
            ("valueforum0", "hardwarefr")
        ])
    }

    /// Success needs LOT-037's confirmation **and** one of this write's own sentences: `W18` (mark unread) and `P03d`
    /// (flag removed) are confirmations too, of other writes.
    static func confirmation(of action: TopicFlagAction, topic: TopicID, _ answer: WriteAnswer) throws(TopicFlagError)
        -> TopicFlagResult {
        let confirmation = try WriteExchange<TopicFlagError>.confirmation(answer)
        let refreshURL = try WriteExchange<TopicFlagError>.refreshURL(of: confirmation)
        let message = confirmation.message
        guard action.confirmations.contains(message) else { throw .unconfirmed(.unexpectedConfirmation(message: message)) }
        return TopicFlagResult(action: action, topic: topic, message: message, refreshURL: refreshURL)
    }

    /// The `.hop` sentence of a page that is not the expected one, to show the user what HFR said.
    static func hopMessage(in html: String, requestURL: URL) -> String? {
        (try? HopResponseParser.classify(html: html, context: .write, requestURL: requestURL))?.message
    }
}
