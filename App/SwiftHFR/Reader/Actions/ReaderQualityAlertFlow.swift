import SwiftUI

// Port of HFRswift/Swift/MessagesView.swift (the AQ prompt `:4506-4543`, MessagePopupPromptSheet `:453-530`, the AQ sheet `:5445-5473`)
// @ 87fe0d1c. Difference: the sheet closes at once and the reader's banner says how it went. GAP-069.
/// The question of « AQ » (LOT-134): the title of a new alert.
struct ReaderQualityAlertFlow: ViewModifier {
    let alerts: QualityAlertActionModel?

    func body(content: Content) -> some View {
        content
            .sheet(item: titleShown) { draft in
                TitlePromptSheet(
                    navigationTitle: "AQ", question: "Créer une Alerte Qualitay sur le post de \(draft.author) ?",
                    placeholder: "Titre de l'alerte", discardTitle: "Abandonner cette alerte ?",
                    // The AQ only refuses a blank title, with nothing to say.
                    problem: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : nil },
                    create: { title in Task { await alerts?.create(draft, title: title) } }
                )
                .presentationDetents([.medium])
            }
    }

    private var titleShown: Binding<QualityAlertActionModel.Draft?> {
        Binding(
            get: { alerts?.prompt },
            set: { if $0 == nil, alerts?.prompt != nil { alerts?.prompt = nil } }
        )
    }
}

extension QualityAlertActionModel {
    /// The model for an appearance's install: the one in progress when a question is open, else a fresh one over the current
    /// services; nil without services (the caller passes none for a saved copy: no account behind it).
    static func reusing(
        _ current: QualityAlertActionModel?, services: QualityAlertServices?, page title: @escaping @MainActor () -> String?,
        confirm: @escaping @MainActor (String) -> Void
    ) -> QualityAlertActionModel? {
        guard let services else { return nil }
        if let current, !current.isIdle { return current }
        return QualityAlertActionModel(services: services, topicTitle: title, confirm: confirm)
    }
}
