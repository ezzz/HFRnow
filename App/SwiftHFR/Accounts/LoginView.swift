import SwiftUI

// Port of HFRswift/Swift/AddAccountView.swift (AddAccountView, `:27-97`) @ 87fe0d1c: the glass card and « Valider » (#545). Differences:
// AutoFill; the login is validated in a fresh session first (LOT-043, GAP-161); the card scrolls when it does not fit.
/// The login sheet: pseudo and password, adapted from legacy `HFRswift/Swift/AddAccountView.swift`.
struct LoginView: View {
    /// Where the form is shown (#1176, HIG › Sheets: one sheet at a time). The main interface presents it as a sheet; inside the
    /// profile sheet it is pushed on that sheet's stack, so closing it lands on the profile, not on another sheet.
    enum Presentation: Sendable, Equatable {
        case sheet
        case pushed

        /// A sheet brings its own navigation stack; a pushed form uses the one it was pushed on.
        var wrapsInNavigationStack: Bool { self == .sheet }
        /// « Annuler » closes the sheet; a pushed form has the system back button, and leaving cancels the login.
        var offersCancelButton: Bool { self == .sheet }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var model: LoginModel
    @FocusState private var focusedField: Field?
    private let presentation: Presentation

    private enum Field {
        case pseudo, password
    }

    /// Creates the sheet for `target`.
    init(target: LoginTarget, accounts: AccountsModel, presentation: Presentation = .sheet) {
        self.presentation = presentation
        _model = State(initialValue: LoginModel(target: target, accounts: accounts))
    }

    var body: some View {
        LoginStack(presentation: presentation) {
            ScrollView {
                VStack(spacing: 16) {
                    if let problem = model.storeProblem {
                        VStack(alignment: .leading, spacing: 12) { AccountStoreProblemSection(problem: problem, model: model) }
                    }
                    card
                }
                .padding(20)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if presentation.offersCancelButton {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Annuler") {
                            model.cancel()
                            dismiss()
                        }
                    }
                }
            }
            .onAppear { focusedField = model.canEditPseudo ? .pseudo : .password }
            .onChange(of: model.didSucceed) { _, succeeded in
                if succeeded { dismiss() }
            }
            .onChange(of: model.errorMessage) { _, message in
                // The message appears below the focused field: VoiceOver would not reach it unprompted.
                if let message { AccessibilityNotification.Announcement(message).post() }
            }
            .onDisappear { model.cancel() }
        }
    }

    /// Legacy's card (`AddAccountView.swift:29-71` @ 87fe0d1c).
    private var card: some View {
        VStack(spacing: 16) {
            Text(model.title).font(.title3).bold().accessibilityAddTraits(.isHeader)
            VStack(spacing: 12) {
                TextField("Pseudo", text: $model.pseudo)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(!model.canEditPseudo)
                    .focused($focusedField, equals: .pseudo)
                    .submitLabel(.next)
                    .onSubmit { focusedField = .password }
                SecureField("Mot de passe", text: $model.password)
                    .textContentType(.password)
                    .focused($focusedField, equals: .password)
                    .submitLabel(.go)
                    .onSubmit { model.submit() }
            }
            .textFieldStyle(.roundedBorder)
            if case .existing = model.target {
                Text("Saisissez le mot de passe de ce compte pour renouveler sa session.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            if let message = model.errorMessage {
                Text(message).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
            }
            Button { model.submit() } label: {
                Group {
                    if model.isSubmitting {
                        ProgressView().accessibilityLabel("Connexion en cours")
                    } else {
                        Text("Valider")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .disabled(!model.canSubmit)
            .buttonStyle(.glassProminent)
        }
        .padding(20)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .glassShadow(opacity: 0.16, radius: 10)
    }
}

/// The login form's container: its own stack as a sheet, none when pushed on another stack (a nested stack would draw two bars).
private struct LoginStack<Content: View>: View {
    let presentation: LoginView.Presentation
    @ViewBuilder var content: Content

    var body: some View {
        if presentation.wrapsInNavigationStack {
            ThemedNavigationStack { content }
        } else {
            content.appScreenBackground()
        }
    }
}
