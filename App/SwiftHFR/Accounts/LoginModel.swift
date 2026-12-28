import Foundation
import Observation

// Port of HFRswift/Swift/AddAccountView.swift (AddAccountView state) and HFRswift/Swift/LoginService.swift (LoginService) @ 2440d79.
// Differences: state moved out of the view; typed errors.
/// State of the login form: fields, submission, error text. The view only binds to it.
@MainActor
@Observable
final class LoginModel {
    /// Pseudo typed by the user.
    var pseudo = ""
    /// Password typed by the user; kept in memory only, cleared once the login succeeds, never stored.
    var password = ""
    /// What the last attempt failed with, ready to show; nil when there is nothing to show.
    private(set) var errorMessage: String?
    /// True while a login runs.
    private(set) var isSubmitting = false
    /// True once the account is logged in and stored: the view dismisses itself.
    private(set) var didSucceed = false

    @ObservationIgnored private let accounts: AccountsModel
    @ObservationIgnored private var task: Task<Void, Never>?

    /// Creates the form.
    init(accounts: AccountsModel) {
        self.accounts = accounts
    }

    /// The account store's launch-time problem, shown above the form with its way out (`AccountStoreProblemSection`, #1951).
    var storeProblem: StoreProblem? { accounts.storeProblem }

    /// True while the account store is read again.
    var isRestoring: Bool { accounts.isRestoring }

    /// Erases the unreadable stored accounts, on the user's confirmed request (LOT-065).
    func eraseStoredAccounts() async {
        await accounts.eraseStoredAccounts()
    }

    /// Reads the account store again (the device was locked).
    func retryRestore() async {
        await accounts.retryRestore()
    }

    /// The form's title, legacy's (`AddAccountView.swift:30` @ 87fe0d1c, #1930).
    var title: String { AccountMessages.addAccount }

    /// Both fields are filled and no attempt runs (legacy `AddAccountView.swift:23-25`).
    var canSubmit: Bool {
        !isSubmitting && !pseudo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty
    }

    /// Starts a login; ignored while one runs or when a field is empty.
    func submit() {
        guard canSubmit else { return }
        isSubmitting = true
        errorMessage = nil
        let pseudo = pseudo
        let password = password
        task = Task { await run(pseudo: pseudo, password: password) }
    }

    /// Waits for the running attempt (tests).
    func waitForSubmission() async {
        await task?.value
    }

    /// Cancels a running attempt (the sheet was dismissed); the session is left as it was (LOT-043).
    func cancel() {
        task?.cancel()
    }

    private func run(pseudo: String, password: String) async {
        do {
            try await accounts.logIn(pseudo: pseudo, password: password)
            self.password = ""
            didSucceed = true
        } catch {
            errorMessage = AccountMessages.message(for: error)
        }
        isSubmitting = false
        task = nil
    }
}
