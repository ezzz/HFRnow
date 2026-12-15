import Foundation
import HFRModels
import HFRNetwork
@testable import SwiftHFR
import Testing

/// #1553 (family L4 of #836): Bookmarks and Alertes Qualitay load, fail, refresh and ask to sign in through the pieces of the main
/// lists. A copy written again in one of these screens fails here.
@MainActor
struct SecondaryListsSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static func text(_ file: String) throws -> String {
        try String(contentsOf: appSources.appending(path: file), encoding: .utf8)
    }

    /// The pull is the system's `.refreshable` (top only) on the lists legacy @ 87fe0d1c pulls (`MainWindow.swift:791`,
    /// `Favorites.swift:747`, `MPListView.swift:625`, `BookmarksPlusView.swift:233`, `AQPlusView.swift:442`) and nowhere else: not on
    /// Catégories, not in the reader (#1904; the parity guard keeps the custom pull out).
    @Test func onlyTheListsLegacyPullsUseTheSystemPullToRefresh() throws {
        let pulled: Set = [
            "Navigation/TopicListView.swift", "Messages/MessageListView.swift", "MPStorage/BookmarksView.swift",
            "QualityAlerts/QualityAlertsView.swift"
        ]
        let enumerator = try #require(FileManager.default.enumerator(at: Self.appSources, includingPropertiesForKeys: nil))
        var found: Set<String> = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let file = String(url.standardizedFileURL.path.dropFirst(Self.appSources.standardizedFileURL.path.count + 1))
            let source = try String(contentsOf: url, encoding: .utf8)
            if source.contains(".refreshable {") { found.insert(file) }
        }
        #expect(found == pulled)
    }

    @Test func theSecondaryListsUseTheSharedPieces() throws {
        let alerts = try Self.text("QualityAlerts/QualityAlertsView.swift")
        for piece in [".refreshable {", ".sceneAwareListLoad(", "ListStateRowView("] {
            #expect(alerts.contains(piece), "the Alertes Qualitay list lost \(piece)")
        }
        #expect(!alerts.contains("exclamationmark.triangle"), "the Alertes Qualitay list draws its own failure label")
        #expect(!alerts.contains("ScreenStateView(") && !alerts.contains("EmptyStateView("), "legacy's lists have no full-screen state")
        let model = try Self.text("QualityAlerts/QualityAlertsModel.swift")
        #expect(model.contains("ContentLoader<[Row]>"), "the Alertes Qualitay list loads through ContentLoader")
        #expect(!model.contains("loadTicket") && !model.contains("enum Failure"), "the Alertes Qualitay model has its own load rules")

        let bookmarks = try Self.text("MPStorage/BookmarksView.swift")
        for piece in [".refreshable {", "SignInPromptView(", "ListStateRowView(", ".buttonStyle(.plain)"] {
            #expect(bookmarks.contains(piece), "Bookmarks lost \(piece)")
        }
        #expect(!bookmarks.contains("ContentUnavailableView"), "Bookmarks draws its own state")
    }

    /// Logged out, Bookmarks asks to sign in as Favoris and Messages do: a button, not a grey sentence (#824, #1317).
    @Test func bookmarksSignedOutOffersTheSignInPrompt() {
        let model = BookmarksModel(mpStorage: nil)
        #expect(model.signInPrompt(current: nil) == SignInPrompt(
            title: "Connecte-toi pour voir tes bookmarks",
            message: "Ajoute un pseudo pour charger tes bookmarks.",
            systemImage: "bookmark",
            action: "Ajouter un pseudo",
            target: .newAccount
        ))
        let account = AccountRow(id: "user1", displayName: "User1", isMain: true, avatar: nil, status: .expired)
        let again = model.signInPrompt(current: account)
        #expect(again?.action == "Se reconnecter")
        #expect(again?.target == .existing(id: "user1", displayName: "User1"))
        #expect(again?.message == "Ta session a expiré : reconnecte-toi pour charger tes bookmarks.")
    }
}
