// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

/// What a draft is written for. Each context has its own draft, so writing a quote, an edit or a private message
/// never touches the reply draft of a topic (the legacy app had a single global draft, audit D §4).
///
/// Coded by the synthesized `Codable`: the case and label names are the keys of the drafts file, pinned by
/// `DraftFileFormatTests` (#1183). Renaming one makes the drafts written before unreadable (each is then set aside with the
/// file, not shown); a change of format is a new `DraftDocument.currentVersion` with a migration on read.
public enum DraftContext: Sendable, Hashable, Codable {
    /// A reply in a topic, written while reading `page` (1-based). The app always writes 1 (`ReplyTarget.draftContext`): the
    /// draft is kept per topic, whatever the page. `page` stays because it is in the key and in the v1 file.
    case reply(topic: TopicID, page: Int)
    /// A new topic in a forum category.
    case newTopic(forum: CategoryID)
    /// A new private message to a recipient, keyed by its `AccountKey` (case and U+200B ignored). Not the wider
    /// `PseudoNormalizer` rule: two live drafts saved under distinct keys would then share one, and a save would drop
    /// the other (LOT-072).
    case privateMessage(recipient: String)
    /// The edit of an existing message (`numreponse`) of a topic.
    case edit(topic: TopicID, post: Int)
    /// A reply set aside in a topic (LOT-101): several per topic, told apart by `id`. `source` is what the text came from, kept
    /// for the picker's label and not part of the identity.
    case archivedReply(topic: TopicID, id: UUID, source: ArchivedDraftSource)
    /// The single global draft of the legacy app (`composerDraftText` / `brouillon`), kept by the legacy import (LOT-067).
    case legacyGlobal

    /// A stable identity string: two contexts designate the same draft exactly when their keys are equal.
    public var storageKey: String {
        switch self {
        case .reply(let topic, let page):
            "reply:\(topic.category.queryValue):\(topic.topic):\(page)"
        case .newTopic(let forum):
            "newtopic:\(forum.queryValue)"
        case .privateMessage(let recipient):
            "mp:\(AccountKey.make(recipient))"
        case .edit(let topic, let post):
            "edit:\(topic.category.queryValue):\(topic.topic):\(post)"
        case .archivedReply(let topic, let id, _):
            "archived:\(topic.category.queryValue):\(topic.topic):\(id.uuidString)"
        case .legacyGlobal:
            "legacy"
        }
    }
}
