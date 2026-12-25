// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRParsing

/// A message the post filter kept, with the page it was read on.
public struct FilteredPost: Sendable, Equatable {
    /// The topic page the message is on.
    public let page: Int
    /// The message block as the page served it (LOT-030).
    public let block: MessageBlock
    /// Its quotes (LOT-032).
    public let quotes: [MessageQuote]
    /// The links of its toolbar (LOT-031), as a visitor's page gives them: the author's profile and the quote link.
    public let actions: MessageActions
    /// Where the page was served: a rewritten quote link is checked against it (#1661).
    public let servedAt: URL?

    /// Creates a kept message.
    public init(
        page: Int, block: MessageBlock, quotes: [MessageQuote], actions: MessageActions = MessageActions(), servedAt: URL? = nil
    ) {
        self.page = page
        self.block = block
        self.quotes = quotes
        self.actions = actions
        self.servedAt = servedAt
    }
}
