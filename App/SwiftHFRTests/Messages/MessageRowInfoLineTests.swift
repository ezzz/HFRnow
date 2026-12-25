@testable import SwiftHFR
import Foundation
import HFRModels
import Testing

struct MessageRowInfoLineTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func thread(
        group: Bool, starter: String = "membre", last: LastPost? = nil, unreadBy: [String] = []
    ) -> PrivateMessageThread {
        let summary = TopicSummary(
            topicID: TopicID(category: .privateMessages, topic: 3_207_033),
            title: "subject", path: "/forum2.php?config=hfr.inc&cat=prive&post=3207033",
            lastPost: last, starterOrInterlocutors: starter
        )
        return PrivateMessageThread(summary: summary, unreadBy: unreadBy, isUnreadByOthers: !unreadBy.isEmpty, isGroup: group)
    }

    private func post(_ author: String, minutesAgo: Double?) -> LastPost {
        LastPost(author: author, path: "/p", date: minutesAgo.map { now.addingTimeInterval(-$0 * 60) })
    }

    @Test("A one-to-one row: the interlocutor on the left, « last poster - time » on the right")
    func oneToOne() {
        let row = thread(group: false, last: post("autre", minutesAgo: 5))
        let line = MessageRowInfoLine.make(thread: row, flagLabel: "⚑ 1 / 2", now: now)
        #expect(line.leading == "membre")
        #expect(line.trailing == "autre - il y a 5 min")
    }

    @Test("A group row: the flag on the left, « Interlocuteurs multiples » without one (`MPListView.swift:775-787` @ 87fe0d1c, #2054)")
    func group() {
        let group = thread(group: true, starter: "Interlocuteurs multiples", last: post("autre", minutesAgo: 90))
        #expect(MessageRowInfoLine.make(thread: group, flagLabel: "⚑ 2 / 3", now: now).leading == "⚑ 2 / 3")
        #expect(MessageRowInfoLine.make(thread: group, flagLabel: nil, now: now).leading == "Interlocuteurs multiples")
    }

    @Test("The time reads as in the topic lists: « il y a 13 min », « il y a 3 h », « 13/01/27 »")
    func timeFormats() {
        func time(_ minutes: Double) -> String? {
            let row = thread(group: false, last: post("autre", minutesAgo: minutes))
            return MessageRowInfoLine.make(thread: row, flagLabel: nil, now: now).trailing
        }
        #expect(time(13) == "autre - il y a 13 min")
        #expect(time(90) == "autre - il y a 1 h")
        #expect(time(3 * 60) == "autre - il y a 3 h")
        #expect(time(36 * 60) == "autre - 13/01/27")
    }

    @Test("A post without a date shows its author alone; no post shows nothing on the right")
    func undatedAndAbsent() {
        let undated = thread(group: false, last: post("autre", minutesAgo: nil))
        #expect(MessageRowInfoLine.make(thread: undated, flagLabel: nil, now: now).trailing == "autre")
        #expect(MessageRowInfoLine.make(thread: thread(group: false), flagLabel: nil, now: now).trailing == nil)
    }

    @Test("A row whose list cell says « Interlocuteurs multiples » is a group too")
    func groupLabelWithoutTooltip() {
        let row = thread(group: false, starter: "Interlocuteurs multiples")
        #expect(MessageRowInfoLine.make(thread: row, flagLabel: "⚑ 1 / 2", now: now).leading == "⚑ 1 / 2")
        #expect(MessageRowInfoLine.make(thread: row, flagLabel: nil, now: now).leading == "Interlocuteurs multiples")
    }

    @Test("Spoken leading: a group's flag in words, other text as it is (#1161)")
    func spokenLeading() {
        #expect(MessageRowInfoLine.spokenLeading("⚑ 2 / 3") == "Page 2 sur 3")
        #expect(MessageRowInfoLine.spokenLeading("autre") == "autre")
        #expect(MessageRowInfoLine.spokenLeading("⚑ x / y") == "⚑ x / y")
    }
}
