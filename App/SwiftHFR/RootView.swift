import SwiftUI

/// Root screen: the root navigation (tab bar or sidebar), built on the current account's session (LOT-081, LOT-170).
///
/// Shown once the stored accounts are read, so the first load is not made logged out and then redone. The navigation is
/// rebuilt from scratch whenever the current session becomes another object (`currentSessionGeneration`): lists and
/// flags of the previous account never stay on screen.
struct RootView: View {
    @Environment(AccountsModel.self) private var accounts
    @Environment(LegacyImportModel.self) private var legacyImport
    @Environment(\.avatarRefresh) private var avatarRefresh
    @Environment(\.sharedPrivateMessageCounts) private var messageCounts
    /// Only one window presents the import summary (LOT-146).
    private let summaryGate = SceneGate(key: "legacyImportSummary")
    @State private var built: (generation: Int, environment: AppEnvironment)?
    /// Where the user was: a new session generation rebuilds the navigation but keeps the tab or destination (legacy keeps it,
    /// `MainWindow.swift:1276-1278`). Nil until the first creation, which applies the start-screen setting.
    @State private var lastDestination: SidebarDestination?
    /// Once per launch, not per session generation (#1712).
    @State private var launchPrefetch = LaunchPrefetch()

    /// What the root screen shows.
    enum Content: Equatable {
        case navigation
        /// The launch import runs before the accounts are read (LOT-158); the worker of #754.
        case importProgress
        case loading
    }

    static func content(hasNavigation: Bool, importIsRunning: Bool) -> Content {
        if hasNavigation { return .navigation }
        return importIsRunning ? .importProgress : .loading
    }

    var body: some View {
        Group {
            switch Self.content(hasNavigation: built != nil, importIsRunning: legacyImport.isRunning) {
            case .navigation:
                if let built {
                    RootNavigationView(
                        environment: built.environment, lastDestination: $lastDestination, launchPrefetch: launchPrefetch
                    )
                        .environment(\.memberAvatars, built.environment.memberAvatars)
                        .id(built.generation)
                }
            case .importProgress:
                LegacyImportProgressView()
            case .loading:
                ProgressView()
            }
        }
        .onChange(of: buildKey, initial: true) { rebuild() }
        // What the legacy import took over, shown once it did something or failed (LOT-158).
        .onChange(of: summaryGate.scenePhase, initial: true) { summaryGate.refresh() }
        .onChange(of: summaryGate.owner) { summaryGate.refresh() }
        .onDisappear { summaryGate.release() }
        .sheet(item: Binding(
            get: { summaryGate.isOpen ? legacyImport.summary : nil }, set: { if summaryGate.isOpen { legacyImport.summary = $0 } }
        )) { summary in
            LegacyImportSummaryView(opened: summary, model: legacyImport) {
                Task {
                    if await legacyImport.retry(currentAccount: accounts.current?.id) { await accounts.readStoreAgain() }
                }
            }
        }
    }

    /// Changes when the navigation must be built again.
    private var buildKey: [Int] {
        accounts.hasRestored ? [accounts.currentSessionGeneration] : []
    }

    private func rebuild() {
        guard accounts.hasRestored else { return }
        let generation = accounts.currentSessionGeneration
        built = (
            generation,
            AppEnvironment.current(
                of: accounts, avatarRefresh: avatarRefresh, privateMessageCount: messageCounts?.count(forGeneration: generation)
            )
        )
    }
}

#Preview {
    let accounts = AccountsModel.preview()
    RootView()
        .environment(accounts)
        .environment(AccountDeletionModel(accounts: accounts, eraser: .inMemory()))
        .environment(LegacyImportModel.preview())
        // As `SwiftHFRApp`: the navigation appears once the (empty) preview store is read.
        .task { await accounts.restore() }
}
