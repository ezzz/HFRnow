import HFRStorage
import SwiftUI

// Port of HFRswift/Swift/AppSettingsView.swift (mpStorageSection, `:533-545`; handleMPStorageToggle and reloadMPStorage, `:233-270`; the
// « Erreur » alert, `:629-633`) @ 87fe0d1c: one switch for the app (GAP-181, #2035). Differences: "Dernier accès" is persisted, and a
// failed sync says why under the switch.
/// The "Stockage MP" section of Réglages (LOT-130). `model` is the current account's; nil when logged out, where the switch of
/// `settings` can only go off.
struct MPStorageSettingsSection: View {
    let model: MPStorageSyncModel?
    let settings: any SettingsStore

    var body: some View {
        ThemedSection("Stockage MP") {
            if let model {
                MPStorageSettingsRows(model: model)
            } else {
                MPStorageLoggedOutRows(appSwitch: MPStorageSwitch(settings: settings))
            }
        }
    }
}

/// The rows of a logged-in account.
struct MPStorageSettingsRows: View {
    @Bindable var model: MPStorageSyncModel

    var body: some View {
        Toggle("Activer le stockage MP", isOn: Binding(get: { model.isOn }, set: { enabled in Task { await model.setEnabled(enabled) } }))
            .disabled(model.status == .working)
            .task { await model.start() }
            .mpStorageErrorAlert($model.switchError)
        if model.isOn {
            LabeledContent("Dernier accès", value: Self.lastSyncText(model.lastSync))
            Button("Resynchroniser MP storage") { Task { await model.resync() } }
                .disabled(model.status == .working)
        }
        if model.status == .working {
            ProgressView().frame(maxWidth: .infinity)
        } else if case .failed(let message) = model.status {
            Text(message).scaledFont(.footnote).foregroundStyle(.red)
        }
        if model.copyIsUnreadable, model.status != .working {
            UnreadableDataRecoveryButton(content: "les données du stockage MP") { await model.discardUnreadableCopy() }
        }
    }

    /// "Dernier accès": the date of the last successful sync on this device, or "Jamais".
    static func lastSyncText(_ date: Date?) -> String {
        date?.formatted(date: .abbreviated, time: .shortened) ?? "Jamais"
    }
}

/// The rows logged out: switching on, or syncing again, asks for an account.
private struct MPStorageLoggedOutRows: View {
    let appSwitch: MPStorageSwitch
    @State private var isOn: Bool
    @State private var error: String?

    init(appSwitch: MPStorageSwitch) {
        self.appSwitch = appSwitch
        _isOn = State(initialValue: appSwitch.isOn)
    }

    var body: some View {
        Toggle("Activer le stockage MP", isOn: Binding(get: { isOn }, set: { enabled in
            if enabled {
                error = MPStorageSyncModel.loginRequired
            } else {
                appSwitch.set(false)
                isOn = false
            }
        }))
        .mpStorageErrorAlert($error)
        if isOn {
            LabeledContent("Dernier accès", value: MPStorageSettingsRows.lastSyncText(nil))
            Button("Resynchroniser MP storage") { error = "Connectez-vous pour relancer le MP storage." }
        }
    }
}

private extension View {
    /// Legacy's « Erreur » alert over Réglages, with `message`.
    func mpStorageErrorAlert(_ message: Binding<String?>) -> some View {
        alert(
            AlertTitles.mpStorageSwitchFailed,
            isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } }),
            presenting: message.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: {
            Text($0)
        }
    }
}
