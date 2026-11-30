import HFRModels
import Testing
@testable import SwiftHFR

/// #901: the reader's « ⋯ › Participants » lists the members the MP list row names (`R123f`, `R610e`); only a group has the entry.
struct GroupParticipantsTests {
    private func thread(group: Bool, interlocutors: [String]) -> PrivateMessageThread {
        let summary = TopicSummary(
            topicID: TopicID(category: .privateMessages, topic: 3_207_033),
            title: "subject", path: "/forum2.php?config=hfr.inc&cat=prive&post=3207033",
            starterOrInterlocutors: group ? "Interlocuteurs multiples" : (interlocutors.first ?? "")
        )
        return PrivateMessageThread(summary: summary, interlocutors: interlocutors, isGroup: group)
    }

    @Test func aGroupListsItsMembersInServedOrder() {
        let names = GroupParticipants.names(of: thread(group: true, interlocutors: ["owner", "user2", "user3"]))
        #expect(names == ["owner", "user2", "user3"])
    }

    @Test func aOneToOneThreadHasNone() {
        #expect(GroupParticipants.names(of: thread(group: false, interlocutors: ["user2"])).isEmpty)
    }

    @Test func blanksAndRepeatsAreDropped() {
        let names = GroupParticipants.names(of: thread(group: true, interlocutors: ["owner", " ", "", "user2", "user2"]))
        #expect(names == ["owner", "user2"])
    }
}
