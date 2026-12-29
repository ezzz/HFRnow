import CoreGraphics
import HFRModels
import HFRStorage
@testable import SwiftHFR

// What only the tests ask of the app and of `HFRStorage`: kept here so production declares nothing no screen calls (#2082). Each
// reads the same state or calls the same code as the app does.

/// The waits on work the app starts and does not await itself.
extension LoginModel {
    /// Waits for the running attempt.
    func waitForSubmission() async {
        await task?.value
    }
}

extension ReplyComposerModel {
    /// Waits for the scheduled autosave.
    func waitForAutosave() async {
        await autosave?.value
    }

    /// The scheduled autosave: kept before a call that should settle it, then awaited (#1194).
    var pendingAutosave: Task<Void, Never>? { autosave }
}

extension ImageViewerModel {
    /// Returns when the download started so far is over (a signal, never a delay).
    func settle() async {
        await task?.value
    }
}

extension MemberAvatarPrefetcher {
    /// The lookup's login now (tests check the app wires the environment's session).
    func currentLoginState() async -> ProfileLoginState { await lookup.loginState() }
}

extension ReaderMessageEditMenu {
    /// The menu currently shown, nil once it closed.
    var shownMenu: MessageMenu? { shown?.menu }

    /// The rectangle the callout on screen points at, in the web view's coordinates.
    var shownTarget: CGRect? { shown?.target }
}

extension ComposerHistory {
    /// How many steps undo can go back.
    var undoCount: Int { undoStack.count }
}

extension QualityAlertsModel {
    /// The launch count without its wait: it reads the feed when no root read it yet, and counts from the kept one after.
    func countNow() async {
        await checkAtLaunch(sleep: { _ in })
    }
}

extension CredentialStore {
    /// Stored accounts, main flag included.
    func accounts() throws -> [Account] {
        try load().accounts
    }

    /// The main account, if any.
    func mainAccount() throws -> Account? {
        try load().main
    }
}

extension AppSmileyFavoritesStore {
    /// Whether `code` is a favourite of the account.
    func contains(code: String, account: String) -> Bool {
        favorites(for: account).contains { $0.code == code }
    }
}

extension PseudoListStore {
    /// Whether `pseudo` is on the account's blocklist, by the store's own matching rule.
    func isBlocked(_ pseudo: String, account: String) -> Bool {
        let target = PseudoNormalizer.comparisonForm(pseudo)
        return blocklist(for: account).contains { PseudoNormalizer.comparisonForm($0.pseudo) == target }
    }
}

typealias InMemoryPseudoListPersistence = InMemorySmallStorePersistence<PseudoListDocument>
