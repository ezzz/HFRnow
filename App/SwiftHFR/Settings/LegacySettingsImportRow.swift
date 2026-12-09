import SwiftUI

// Port of none @ 87fe0d1c: legacy was the app this update replaces and never imported its data (GAP-170). The run itself is
// LOT-158's `LegacyImportModel.retry`; this row only offers it from the Legacy section of Réglages › Thème (#1833).
/// « Importer les réglages de l'ancienne app »: runs the legacy import again (every step not done yet) and, when it imported
/// something, the root screen's summary sheet says what.
struct LegacySettingsImportRow: View {
    @Environment(LegacyImportModel.self) private var legacyImport
    @Environment(AccountsModel.self) private var accounts

    var body: some View {
        Button {
            Task {
                if await legacyImport.retry(currentAccount: accounts.current?.id) { await accounts.readStoreAgain() }
            }
        } label: {
            HStack {
                Text("Importer les réglages de l’ancienne app")
                Spacer(minLength: 0)
                if legacyImport.isRunning { ProgressView() }
            }
        }
        .disabled(legacyImport.isRunning)
    }
}
