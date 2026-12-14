import HFRModels
import HFRStorage

// Port of HFRswift/Swift/MPListView.swift (topicsDecoratedWithMPStorageFlags, :354-373) @ 87fe0d1c: the row's flag, as legacy
// reads it whenever MP storage is on. Moved out of Experimental/ (#1806); `local` is the one input of « MP multiples → dark
// topic » (#858): without the option it is nil and the position is the flag alone.
/// A group conversation's position as the list uses it (#858): the furthest of the app's own and the MPStorage flag.
struct MPConversationPosition: Equatable, Sendable {
    /// The page, from 1.
    var page: Int
    /// The message to open at (`#t<numreponse>`); nil when unknown (a flag without a usable `href`).
    var message: Int?

    /// The furthest of `local` and `flag` (legacy compares pages, `:3590`; the message breaks a tie); nil when neither is
    /// usable.
    static func furthest(local: ReadingPosition?, flag: MPStorageMPFlag?) -> MPConversationPosition? {
        let mine = local.map { MPConversationPosition(page: max($0.page, 1), message: $0.messageNumber) }
        let theirs = flag.flatMap { flag in
            flag.page.flatMap { $0 > 0 ? MPConversationPosition(page: $0, message: flag.messageNumber) : nil }
        }
        guard let mine else { return theirs }
        guard let theirs else { return mine }
        return (theirs.page, theirs.message ?? 0) > (mine.page, mine.message ?? 0) ? theirs : mine
    }
}
