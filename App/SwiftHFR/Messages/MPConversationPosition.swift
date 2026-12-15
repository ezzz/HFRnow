import HFRModels
import HFRStorage

// Port of HFRswift/Swift/MPListView.swift (topicsDecoratedWithMPStorageFlags, :354-373) @ 87fe0d1c: the row's flag, as legacy
// reads it whenever MP storage is on (#1806).
/// A group conversation's position as the list uses it: the MPStorage flag's.
struct MPConversationPosition: Equatable, Sendable {
    /// The page, from 1.
    var page: Int
    /// The message to open at (`#t<numreponse>`); nil when unknown (a flag without a usable `href`).
    var message: Int?

    /// The position `flag` holds; nil without a flag or without a usable page (legacy reads the page from the flag's `href`,
    /// `:362-368`).
    static func of(flag: MPStorageMPFlag?) -> MPConversationPosition? {
        flag.flatMap { flag in
            flag.page.flatMap { $0 > 0 ? MPConversationPosition(page: $0, message: flag.messageNumber) : nil }
        }
    }
}
