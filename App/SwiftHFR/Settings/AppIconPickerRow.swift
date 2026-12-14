import HFRStorage
import SwiftUI

// Port of HFRswift/Swift/AppSettingsView.swift (icon Picker, lines 411-416: a text menu of the eight options, disabled where alternate
// icons are not supported; `applyIconSelection`, 221-231) @ 87fe0d1c. Differences: the checked row follows the system's current icon,
// the alert is legacy's (« Erreur », `:632-636`), and the key is written once the system accepted the icon (legacy writes it first).
/// The « Icône » row of Réglages: a menu picker of legacy's icons, by title.
struct AppIconPickerRow: View {
    @State private var model: AppIconSettingsModel

    /// Reads the choice from `store`.
    init(store: any SettingsStore, switcher: any AlternateIconSwitching = SystemAlternateIconSwitcher()) {
        _model = State(initialValue: AppIconSettingsModel(store: store, switcher: switcher))
    }

    var body: some View {
        Picker("Icône", selection: Binding(get: { model.selection }, set: { option in Task { await model.select(option) } })) {
            ForEach(AppIconOption.allCases) { option in
                Text(option.title).tag(option)
            }
        }
        .disabled(!model.isAvailable || model.isSwitching)
        .alert(
            AlertTitles.iconChangeFailed,
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

#Preview("Icône") {
    Form { AppIconPickerRow(store: InMemorySettingsStore()) }
}
