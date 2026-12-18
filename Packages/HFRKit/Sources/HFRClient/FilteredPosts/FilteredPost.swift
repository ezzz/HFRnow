// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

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

    /// Creates a kept message.
    public init(page: Int, block: MessageBlock, quotes: [MessageQuote]) {
        self.page = page
        self.block = block
        self.quotes = quotes
    }
}
