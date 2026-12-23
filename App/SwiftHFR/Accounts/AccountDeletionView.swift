import SwiftUI

// Port of HFRswift/Swift/PlusTab.swift (AccountDeletionView, `:79-107`) @ 87fe0d1c, shown by the sidebar (`MainWindow.swift:2017-2018`).
// The iPhone's Plus row opens the mail at once, without this screen (`PlusView`).
/// « Supprimer mon compte » in the sidebar layout: prepares the mail to HFR.
struct AccountDeletionView: View {
    @State private var request = AccountDeletionRequest()

    var body: some View {
        ContentUnavailableView {
            Label("Supprimer mon compte", systemImage: "trash")
        } description: {
            Text("Une demande de suppression sera préparée dans l’application Mail.")
        } actions: {
            Button("Préparer la demande", role: .destructive) { request.prepare() }
        }
        .navigationTitle("Supprimer mon compte")
        .accountDeletionMail(request, unavailableMessage: "Aucun compte mail n’est configuré sur cet appareil.")
    }
}

#Preview {
    NavigationStack { AccountDeletionView() }
}
