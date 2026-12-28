import SwiftUI

// Port of HFRswift/Swift/AddAccountView.swift (AddAccountView, `:27-97`) @ 87fe0d1c: the glass card and « Valider » (#545). Differences:
// AutoFill; the login is validated in a fresh session first (LOT-043, GAP-161); the card scrolls when it does not fit.
/// The login sheet: pseudo and password, adapted from legacy `HFRswift/Swift/AddAccountView.swift`.
struct LoginView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: LoginModel
    @FocusState private var focusedField: Field?

    private enum Field {
        case pseudo, password
    }

    /// Creates the sheet.
    init(accounts: AccountsModel) {
        _model = State(initialValue: LoginModel(accounts: accounts))
    }

    var body: some View {
        ThemedNavigationStack {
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
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") {
                        model.cancel()
                        dismiss()
                    }
                }
            }
            .onAppear { focusedField = .pseudo }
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
