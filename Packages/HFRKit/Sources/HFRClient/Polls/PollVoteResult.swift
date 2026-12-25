// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

/// HFR's confirmation of a poll vote, or of « Voir les résultats » (the same sentence, `W684`).
public struct PollVoteResult: Sendable, Equatable {
    /// The topic of the poll, read from the form's `cat` and `numeropost`.
    public var topic: TopicID
    /// The answers voted for: their 1-based positions, the `PollOption.id`s; empty for « Voir les résultats », which votes for none.
    public var choices: Set<Int>
    /// HFR's sentence, "Votre vote a bien été pris en compte !".
    public var message: String
    /// The page of the topic HFR refreshes to (page 1 in `W42`, whose form had `page=1`; whether HFR echoes another
    /// form page is pending capture); reload it to show the results. Always `https` on `forum.hardware.fr` (LOT-037).
    public var refreshURL: URL

    /// The answer voted for when there is exactly one; nil otherwise.
    public var choice: Int? { choices.count == 1 ? choices.first : nil }

    /// Creates a result.
    public init(topic: TopicID, choices: Set<Int>, message: String, refreshURL: URL) {
        self.topic = topic
        self.choices = choices
        self.message = message
        self.refreshURL = refreshURL
    }

    /// Creates the result of a single-choice vote, or of « Voir les résultats » (nil).
    public init(topic: TopicID, choice: Int?, message: String, refreshURL: URL) {
        self.init(topic: topic, choices: choice.map { [$0] } ?? [], message: message, refreshURL: refreshURL)
    }
}
