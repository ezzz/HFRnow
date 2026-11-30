import HFRModels
import HFRParsing
import SwiftUI

/// The members of a group MP, for the reader's « ⋯ › Participants » (#901, operator decision 2026-11-29).
///
/// New in SwiftHFR: legacy names them nowhere but the list row's tooltip. The source is the MP list row's `sujetCase6`
/// `span[title]` (`R123f`, `R610e`, `R610f`; `PrivateMessageThread.interlocutors`, LOT-023): the thread pages (`R123b`,
/// `R123d`) and a member's composer (`R123e`) carry no roster, and `newdest` exists for the owner only (`R123c`).
enum GroupParticipants {
    /// The names to list, in the order HFR serves them (owner first, `R123f`); empty unless `thread` is a group, so a
    /// one-to-one MP offers no entry. Blank names are dropped and a name served twice is kept once (`pseudoComparisonKey`).
    static func names(of thread: PrivateMessageThread) -> [String] {
        guard thread.isGroup else { return [] }
        var seen = Set<String>()
        return thread.interlocutors.filter { name in
            !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && seen.insert(HFRText.pseudoComparisonKey(name)).inserted
        }
    }
}

/// The list of participants of a group MP, in a sheet.
struct GroupParticipantsSheet: View {
    let pseudos: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(pseudos, id: \.self) { pseudo in
                Label(pseudo, systemImage: "person")
            }
            .navigationTitle("Participants")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
