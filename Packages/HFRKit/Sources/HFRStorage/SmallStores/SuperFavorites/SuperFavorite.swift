// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels

/// One super-favourite topic of an account.
public struct SuperFavorite: Sendable, Hashable, Codable {
    /// The topic: category and number, since a topic number alone is only unique inside its category.
    public var topic: TopicID
    /// When the topic was marked; part of the stored format.
    public var addedAt: Date

    /// Creates a super-favourite.
    public init(topic: TopicID, addedAt: Date) {
        self.topic = topic
        self.addedAt = addedAt
    }
}
