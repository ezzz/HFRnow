import Foundation
import HFRModels
import HFRParsing
@testable import SwiftHFR
import Testing

/// #714: which pseudo an MP row's avatar is read for, on the rows the parser really produces from the captured lists.
@MainActor
struct MessageRowAvatarTests {
    private static let listURL = "https://forum.hardware.fr/forum1.php?config=hfr.inc&cat=prive&page=1"

    private func threads(_ capture: String) throws -> [PrivateMessageThread] {
        let body = try LiveTopicPageSourceTests.capture(capture)
        return try PrivateMessageListParser.parse(try #require(String(data: body, encoding: .utf8)), pageURL: Self.listURL).threads
    }

    @Test("A one-to-one row shows its interlocutor's avatar; a group row keeps the group icon (R13u1 rows)")
    func capturedRows() throws {
        let rows = try threads("R13u1-mp-list-recipient-unread.html")
        let oneToOne = try #require(rows.first { !$0.isGroup })
        let subject = MessageRowView.avatarSubject(of: oneToOne)
        #expect(!subject.isGroup)
        #expect(subject.pseudo == oneToOne.summary.starterOrInterlocutors.trimmingCharacters(in: .whitespacesAndNewlines))
        #expect(subject.pseudo?.isEmpty == false)
        let group = try #require(rows.first { $0.isGroup })
        let groupSubject = MessageRowView.avatarSubject(of: group)
        #expect(groupSubject.isGroup && groupSubject.pseudo == nil)
    }

    @Test("A group row whose flag hides « Interlocuteurs multiples » says so to VoiceOver, a one-to-one row says nothing (#1158)")
    func groupRowIsSpoken() throws {
        let rows = try threads("R13u1-mp-list-recipient-unread.html")
        for row in rows {
            let flagged = MessageRowView.accessibilityValue(of: row, isUnread: false, showsFlag: true)
            #expect(flagged == (row.isGroup ? "Conversation de groupe" : ""))
            #expect(MessageRowView.accessibilityValue(of: row, isUnread: false, showsFlag: false).isEmpty, "the row's own text says it")
        }
        #expect(rows.contains { $0.isGroup } && rows.contains { !$0.isGroup })
        // Same rule as the icon: a row that only carries the label of a group is a group too.
        #expect(MessageRowView.accessibilityValue(of: thread(starter: "Interlocuteurs multiples"), isUnread: false, showsFlag: true)
            == "Conversation de groupe")
    }

    @Test("A group row never leaks a member's pseudo (R123a)")
    func everyRow() throws {
        for name in ["R13u1-mp-list-recipient-unread.html", "R123a-mp-list-group-owner.html"] {
            for thread in try threads(name) {
                let subject = MessageRowView.avatarSubject(of: thread)
                #expect(subject.isGroup == thread.isGroup)
                #expect(subject.pseudo == nil || !thread.isGroup)
            }
        }
    }

    private func thread(starter: String, interlocutors: [String] = [], isGroup: Bool = false) -> PrivateMessageThread {
        let summary = TopicSummary(
            topicID: TopicID(category: .privateMessages, topic: 1), title: "t", path: "/forum2.php?config=hfr.inc&cat=prive&post=1",
            starterOrInterlocutors: starter
        )
        return PrivateMessageThread(summary: summary, interlocutors: interlocutors, isGroup: isGroup)
    }

    @Test("The interlocutor list wins over the starter cell, whitespace is trimmed, a blank name has no avatar")
    func normalisation() {
        #expect(MessageRowView.avatarSubject(of: thread(starter: "other", interlocutors: ["user2"])).pseudo == "user2")
        #expect(MessageRowView.avatarSubject(of: thread(starter: " user2 \n")).pseudo == "user2")
        #expect(MessageRowView.avatarSubject(of: thread(starter: "  ")).pseudo == nil)
        #expect(!MessageRowView.avatarSubject(of: thread(starter: "")).isGroup)
    }

    @Test("The label alone is a group, as in legacy; a pseudo that holds the word keeps their avatar")
    func multiplesLabel() {
        #expect(MessageRowView.avatarSubject(of: thread(starter: "Interlocuteurs multiples")).isGroup)
        #expect(!MessageRowView.avatarSubject(of: thread(starter: "multiples42")).isGroup)
        #expect(MessageRowView.avatarSubject(of: thread(starter: "multiples42")).pseudo == "multiples42")
    }
}
