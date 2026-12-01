import HFRModels
import HFRStorage
import SwiftUI

// The states and banners of `TopicListView`, in a file of their own to keep it under SwiftLint's length limits (#425).

/// Every section is folded and the options hide folded sections (legacy `allSectionsCollapsedState`).
struct AllSectionsCollapsedView: View {
    let options: FavoritesOptionsModel

    var body: some View {
        ContentUnavailableView {
            Label("Toutes les sections sont repliées", systemImage: "list.bullet.circle")
        } description: {
            Text("La vue filtrée masque les sections repliées.")
        } actions: {
            Button("Afficher les sections repliées") { options.showCollapsedSectionsFromEmptyState() }
            Button("Tout déplier") { Task { await options.expandAllFromEmptyState() } }
        }
    }
}

/// A sign-in prompt as an empty state: its button opens the login of its target, or the accounts when the store has a problem.
struct SignInPromptView: View {
    let prompt: SignInPrompt
    let refresh: () async -> Void
    @Environment(AccountsModel.self) private var accounts: AccountsModel?
    @State private var loginTarget: LoginTarget?
    @State private var showsAccounts = false

    var body: some View {
        EmptyStateView(
            title: prompt.title, symbol: prompt.systemImage, message: prompt.message,
            action: (prompt.action, { openLogin() }), refresh: refresh
        )
        .sheet(item: $loginTarget) { target in
            if let accounts { LoginView(target: target, accounts: accounts) }
        }
        .sheet(isPresented: $showsAccounts) { AccountsView() }
    }

    /// As the account button: a damaged account store is repaired in the accounts, not by adding another.
    private func openLogin() {
        if accounts?.storeProblem == nil { loginTarget = prompt.target } else { showsAccounts = true }
    }
}

/// What a list says when it has no row, besides HFR's own notice (#1543): the topic lists and Messages differ only by these.
struct EmptyReasonTexts: Equatable {
    /// Title when the list is legitimately empty.
    let nothingTitle: String
    /// Symbol of every reason but the login wall, which is a lock on every list.
    let symbol: String
    /// What a login wall says when HFR gave no notice.
    let signInMessage: String

    static let topics = EmptyReasonTexts(nothingTitle: "Aucun sujet", symbol: "tray", signInMessage: "Connecte-toi pour voir cette liste.")

    /// The Messages list; the switch position names what is missing (the page may hold none of it though later pages exist).
    static func messages(segment: MPSegment) -> EmptyReasonTexts {
        let title = switch segment {
        case .group: "Aucun MP multiple"
        case .oneToOne: "Aucun MP individuel"
        case .all: "Aucun message privé"
        }
        return EmptyReasonTexts(nothingTitle: title, symbol: "envelope", signInMessage: "Connecte-toi pour lire tes messages privés.")
    }
}

/// The empty state of a list, by reason (#1543). The login wall draws a lock on every list (the topic lists drew a tray).
struct EmptyReasonView: View {
    let reason: EmptyReason
    let texts: EmptyReasonTexts
    /// Logged out: legacy's prompt with its button instead of a refresh (#824, #1317); nil on a list that has none.
    var prompt: (AccountRow?) -> SignInPrompt? = { _ in nil }
    let refresh: () async -> Void
    @Environment(AccountsModel.self) private var accounts: AccountsModel?

    var body: some View {
        if let prompt = prompt(accounts?.current) {
            SignInPromptView(prompt: prompt, refresh: refresh)
        } else {
            EmptyStateView(title: title, symbol: symbol, message: message, refresh: refresh)
        }
    }

    var title: String {
        switch reason {
        case .nothing: texts.nothingTitle
        case .signInRequired: "Connexion requise"
        case .notice: "Rien à afficher"
        }
    }

    var symbol: String {
        if case .signInRequired = reason { "lock" } else { texts.symbol }
    }

    var message: String? {
        switch reason {
        case .nothing: nil
        case .signInRequired(let notice): notice ?? texts.signInMessage
        case .notice(let notice): notice
        }
    }
}
