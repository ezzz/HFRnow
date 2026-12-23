import SwiftUI

// No legacy counterpart: legacy's accounts live in MultisManager's defaults, which have no unreadable or newer-version state. The
// Keychain store does (LOT-065), and its way out was in the « Comptes » screen, removed by #1951; it is shown where legacy's
// only account entry leads, the login form (« Ajouter un pseudo », `MainWindow.swift:283-287` @ 87fe0d1c), so a damaged store
// never leaves the user without a way to add an account again.
/// The account store's launch-time problem, above the login form, with what the user can do about it.
struct AccountStoreProblemSection: View {
    let problem: StoreProblem
    let model: LoginModel
    @State private var confirmErase = false

    var body: some View {
        Section {
            ThemedRows {
                StatusLabel(text: AccountMessages.message(for: problem), symbol: "exclamationmark.triangle.fill", tint: .red)
                switch problem {
                case .corrupted:
                    Button("Effacer les comptes enregistrés", role: .destructive) { confirmErase = true }
                        // LOT-065: the stored accounts are never erased silently.
                        .confirmationDialog("Effacer les comptes enregistrés ?", isPresented: $confirmErase, titleVisibility: .visible) {
                            Button("Effacer", role: .destructive) { Task { await model.eraseStoredAccounts() } }
                        }
                case .unavailable:
                    Button("Réessayer") { Task { await model.retryRestore() } }
                        .disabled(model.isRestoring)
                case .newerVersion:
                    EmptyView()
                }
            }
        }
    }
}
