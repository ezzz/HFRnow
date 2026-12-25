import SwiftUI

// Port of the alerts of Classes/MPStorage.m (`:91-131`, `:762-764`, `:845-870`, `:888-891`) @ 87fe0d1c, with « OK » and « Annuler » of
// HFRSwiftAlertPresenter (`HFRswift/Swift/Common.swift:138-150`). Difference: « Annuler » turns the storage off on both paths; legacy
// leaves it on when the thread disappeared, and asks again at the next launch.
/// What the MP storage asks and says over whatever is on screen: the creation question, and why the storage went off. Attached to the
/// root and to the sheets a write can come from (the profile), reading the session's model from the environment.
struct MPStorageAlerts: ViewModifier {
    @Environment(MPStorageSyncModel.self) private var model: MPStorageSyncModel?

    func body(content: Content) -> some View {
        content
            .alert(AlertTitles.mpStorageCreation, isPresented: creationShown) {
                Button(AlertVerbs.cancel, role: .cancel) { Task { await model?.answerCreation(false) } }
                Button("OK") { Task { await model?.answerCreation(true) } }
            } message: {
                Text(MPStorageSyncModel.creationQuestion)
            }
            .alert(AlertTitles.mpStorageOff, isPresented: warningShown, presenting: model?.warning) { _ in
                Button("OK", role: .cancel) {}
            } message: {
                Text($0)
            }
    }

    private var creationShown: Binding<Bool> {
        Binding(get: { model?.asksCreation ?? false }, set: { if !$0 { model?.asksCreation = false } })
    }

    private var warningShown: Binding<Bool> {
        Binding(get: { model?.warning != nil }, set: { if !$0 { model?.warning = nil } })
    }
}

extension View {
    /// The MP storage's question and warnings (`MPStorageAlerts`).
    func mpStorageAlerts() -> some View { modifier(MPStorageAlerts()) }
}
