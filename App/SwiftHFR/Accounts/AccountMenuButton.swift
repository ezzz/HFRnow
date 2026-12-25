import SwiftUI

// Port of HFRswift/Swift/MainToolbar.swift (MainToolbarContent, `:60-66`; ToolbarProfileImage) @ 87fe0d1c, of
// HFRswift/Swift/MainWindow.swift (CategoriesListView.accountMenuItems) and HFRswift/Swift/AccountMenuViews.swift (AccountMenuRow)
// @ 2440d79. Differences: a pushed category topic list carries it after its back button (#425, `MainWindow.swift:803-818` @
// 87fe0d1c); other pushed screens have none; an expired session shows the badge symbol instead of the avatar; « Déconnexion »
// (#430, UXD-21) removes the current account after a confirmation, as `MainWindow.swift:242-248, 291` and
// `Favorites.swift:869-904` @ 87fe0d1c. No accounts screen and no re-login item (#1951): legacy's menu is the accounts,
// « Ajouter un pseudo » and « Déconnexion » (`MainWindow.swift:272-293` @ 87fe0d1c).
/// Toolbar entry to the accounts, as legacy's account menu (`HFRswift/Swift/MainWindow.swift:272-293` @ 87fe0d1c): switch
/// account, add one, log out. Logged out it is the same menu: « Ajouter un pseudo », and « Déconnexion » greyed (#2036).
struct AccountMenuButton: View {
    /// Top left, as legacy (`MainToolbar.swift:60-66` @ 87fe0d1c), on Catégories, Favoris and Messages.
    static let placement = ToolbarItemPlacement.topBarLeading

    /// The placement on `kind`'s display: top left, except on the iPhone Duo cover screen, where the bars are one column on the
    /// right edge (no left or right in it) and the button is drawn at the same spot either way. There it takes the trailing slot:
    /// iOS 27.2 lays a screen's `.bottomBar` items (a pushed list's « Retour », `coverScreenBottomBackButton`) in an empty trailing
    /// slot, at the top of the column, and honours their flexible spacer only once that slot holds an item (measured on the Duo
    /// simulator, #1239; the cause of GAP-713's legacy defect).
    static func placement(on kind: PhoneDisplayKind) -> ToolbarItemPlacement {
        kind.placesThumbActionsAtBottom ? .topBarTrailing : placement
    }

    @Environment(AccountsModel.self) private var accounts
    @State private var loginTarget: LoginTarget?
    @State private var actionError: String?
    @State private var actionErrorTitle = AlertTitles.accountSwitchFailed
    @State private var confirmLogOut = false

    var body: some View {
        Group {
            if !accounts.hasRestored {
                // Until the store is read, neither "logged out" nor an account list would be true.
                Button("Comptes", systemImage: "person.crop.circle") {}
                    .disabled(true)
            } else {
                Menu {
                    Group {
                        if !accounts.rows.isEmpty {
                            ForEach(accounts.rows) { row in
                                Button {
                                    select(row)
                                } label: {
                                    AccountMenuRow(content: AccountMenuRowContent(row))
                                }
                                .accessibilityValue(row.status == .expired ? "Session expirée" : "")
                                .accessibilityAddTraits(row.isMain ? .isSelected : [])
                            }
                            Divider()
                        }
                        Button(AccountMessages.addAccount, systemImage: "person.badge.plus") { loginTarget = .newAccount }
                        Divider()
                        Button(AlertTitles.logOut, systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            confirmLogOut = true
                        }
                        .destructiveMenuItem()
                        .disabled(!AccountMenuLogout.isAvailable(hasCurrentAccount: accounts.current != nil))
                    }
                    .menuItemsInLabelColor()
                } label: {
                    menuLabel
                }
                .accessibilityLabel(accounts.current?.displayName ?? "Comptes")
                .accessibilityValue(accounts.current?.status == .expired ? "Session expirée" : "")
            }
        }
        .sheet(item: $loginTarget) { target in
            LoginView(target: target, accounts: accounts)
        }
        .alert(AlertTitles.logOut, isPresented: $confirmLogOut) {
            Button(AlertVerbs.cancel, role: .cancel) {}
            Button(AlertVerbs.logOut, role: .destructive) { logOut() }
        } message: {
            Text(AccountMenuLogout.confirmationMessage)
        }
        .alert(actionErrorTitle, isPresented: errorBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    /// The current account's avatar (legacy's `ToolbarProfileImage`), or the person symbol.
    @ViewBuilder
    private var menuLabel: some View {
        switch AccountMenuLabelContent.content(hasAvatar: accounts.current?.avatar != nil, status: accounts.current?.status) {
        case .avatar:
            AccountAvatarView(image: accounts.current?.avatar, size: 32)
                .glassEffect(.regular, in: .circle) // `MainToolbar.swift:74-78` @ 87fe0d1c (#545)
                .accessibilityHidden(true)
        case .placeholder:
            // Legacy's placeholder of an account without an avatar, on the same glass circle (`MainToolbar.swift:74-112` @ 87fe0d1c, #545).
            Image(systemName: "person.crop.circle")
                .resizable()
                .scaledToFit()
                .padding(4)
                .frame(width: 32, height: 32)
                .glassEffect(.regular, in: .circle)
                .accessibilityHidden(true)
        case .symbol(let name):
            Image(systemName: name)
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } })
    }

    private func logOut() {
        do {
            try accounts.logOutCurrent()
        } catch {
            actionErrorTitle = AlertTitles.accountRemoveFailed
            actionError = AccountMessages.message(for: error)
        }
    }

    private func select(_ row: AccountRow) {
        do {
            try accounts.select(row.id)
        } catch {
            actionErrorTitle = AlertTitles.accountSwitchFailed
            actionError = AccountMessages.message(for: error)
        }
    }
}

/// The « Déconnexion » item of the account menu (#430).
enum AccountMenuLogout {
    /// Legacy disables it with no current account (`Favorites.swift:869-871` @ 87fe0d1c).
    static func isAvailable(hasCurrentAccount: Bool) -> Bool { hasCurrentAccount }

    /// The alert's question, legacy's wording (`Favorites.swift:903` @ 87fe0d1c).
    static let confirmationMessage = "Déconnecter le compte courant ?"
}

/// What the account menu's label shows.
enum AccountMenuLabelContent: Equatable {
    /// The current account's avatar.
    case avatar
    /// The person of an account without an avatar.
    case placeholder
    /// An SF Symbol.
    case symbol(String)

    /// The avatar when the account has one, the person placeholder otherwise; an expired session always shows the badge.
    static func content(hasAvatar: Bool, status: AccountSessionStatus?) -> AccountMenuLabelContent {
        if status == .expired { return .symbol("person.crop.circle.badge.exclamationmark") }
        return hasAvatar ? .avatar : .placeholder
    }
}

extension View {
    /// Puts the account button at the top left of this main root's bar (#1057; `AccountMenuButton.placement(on:)`); nothing when
    /// `isShown` is false (a list column that has none, `SidebarAccountMenu`).
    func accountMenuToolbarItem(isShown: Bool = true) -> some View {
        modifier(AccountMenuToolbarItem(isShown: isShown))
    }
}

private struct AccountMenuToolbarItem: ViewModifier {
    let isShown: Bool
    @Environment(\.phoneDisplayKind) private var phoneDisplayKind

    func body(content: Content) -> some View {
        content.toolbar {
            if isShown { ToolbarItem(placement: AccountMenuButton.placement(on: phoneDisplayKind)) { AccountMenuButton() } }
        }
    }
}
