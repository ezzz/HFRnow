import Foundation
import HFRModels

// Port of HFRswift/Swift/MPListView.swift (MPRowView.interlocutorLabel, trailingLabel) @ 87fe0d1c, :775-792. No difference: a group
// row reads « Interlocuteurs multiples », or « ⚑ page / pages » when its MPStorage flag is known (MP storage on), and the time is the
// topic lists' (`TopicRowInfoLine.dateLabel`, `Classes/ObjCTopicListParser.m:427-451`, #2054, which replaces #900).
/// The one info line under an MP row's title: `leading` on the left, `trailing` (« last poster - time ») on the right.
struct MessageRowInfoLine: Equatable {
    /// What a group row says without a flag (`MPListView.swift:784`).
    static let groupLabel = "Interlocuteurs multiples"

    /// The interlocutor of a one-to-one thread; « ⚑ page / pages » or « Interlocuteurs multiples » of a group thread.
    var leading: String?
    /// « last poster - time », or the poster alone when the post has no date; nil without a last post.
    var trailing: String?

    /// What the row shows. `flagLabel` is the group's MPStorage position (`MessageListModel.flagLabel(for:)`), nil with MP storage off.
    static func make(thread: PrivateMessageThread, flagLabel: String?, now: Date = .now) -> MessageRowInfoLine {
        let leading: String?
        // The same group test as the avatar: a span without tooltip stays non-group in the parser but reads « Interlocuteurs multiples ».
        if MessageRowView.avatarSubject(of: thread).isGroup {
            leading = flagLabel ?? groupLabel
        } else {
            let who = thread.summary.starterOrInterlocutors.trimmingCharacters(in: .whitespacesAndNewlines)
            leading = who.isEmpty ? nil : who
        }
        let author = thread.summary.lastPost?.author ?? ""
        return MessageRowInfoLine(
            leading: leading, trailing: TopicRowInfoLine.trailing(thread.summary, now: now) ?? (author.isEmpty ? nil : author)
        )
    }

    /// Spoken form of a group's « ⚑ page / pages » (#1161): « Page 2 sur 3 »; any other text is read as it is.
    static func spokenLeading(_ leading: String) -> String {
        let parts = leading.dropFirst(2).split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
        guard leading.hasPrefix("⚑ "), parts.count == 2, Int(parts[0]) != nil, Int(parts[1]) != nil else { return leading }
        return "Page \(parts[0]) sur \(parts[1])"
    }
}
