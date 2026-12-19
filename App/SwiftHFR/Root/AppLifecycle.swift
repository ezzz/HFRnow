import HFRStorage
import SwiftUI

// Port: none @ 87fe0d1c (legacy's app delegate runs this work once; `HFRswiftApp.swift:25-35` @ 87fe0d1c attaches the scene phase
// handler to the `WindowGroup` scene). Differences: the handlers run from the content of every window, so they are functions of
// one object that act once however many windows call them (LOT-146, GAP-219).
/// What the app does once for all its windows: the launch sequence, and the reaction to a change of account or of scene phase.
///
/// The `App`'s content closures run once per window and the phase it reads is the aggregate of all windows, so every window
/// calls these functions for each change; only the first call of a change does the work.
@MainActor
final class AppLifecycle {
    /// The side effects, so a test counts and orders them without the models.
    struct Steps: Sendable {
        /// The legacy import of the launch (LOT-158).
        var importLegacy: @MainActor () async -> Void
        /// The stored accounts and their sessions (LOT-081).
        var restoreAccounts: @MainActor () async -> Void
        /// An account became current: the import goes on with it (LOT-067 D3).
        var importForAccount: @MainActor (String?) async -> Void
        /// Back in the foreground: sessions the forum did not confirm are checked again (#300).
        var recheckSessions: @MainActor () async -> Void
        /// The next background MP check (LOT-140).
        var scheduleBackgroundCheck: @MainActor () async -> Void
        /// The cache areas' budgets (`CacheDirectory.evictAll`), and the purge of the pages saved by the removed offline
        /// reading (#1948).
        var evictCaches: @MainActor () async -> Void
        /// An account became current: the notification prompt, in context rather than at launch (#1172).
        var askNotificationPermission: @MainActor (String?) async -> Void
    }

    private let events = AppWideEvents()
    private let steps: Steps
    private var launchTask: Task<Void, Never>?

    init(steps: Steps) {
        self.steps = steps
    }

    /// The launch sequence, import then restore, once. A window that asks while it runs waits for the same run:
    /// reading the accounts before the import wrote them would hide what it took over until the next launch (LOT-158).
    func launch() async {
        if let launchTask { return await launchTask.value }
        let task = Task { [steps] in
            await steps.importLegacy()
            await steps.restoreAccounts()
        }
        launchTask = task
        await task.value
    }

    /// The cache budgets, once per launch.
    func evictCachesOnce() async {
        guard events.firstTime("cacheEviction") else { return }
        await steps.evictCaches()
    }

    /// The current account changed: the notification prompt, then the import goes on with it, once for the change. The prompt
    /// comes first: right after the login it answers, never later over the import's own summary.
    func currentAccountChanged(to account: String?) async {
        guard events.isNew(account, for: "currentAccount") else { return }
        await steps.askNotificationPermission(account)
        await steps.importForAccount(account)
    }

    /// The scene phase changed: re-check the sessions when active, schedule the background check when in the background.
    func scenePhaseChanged(to phase: ScenePhase) async {
        guard events.isNew(phase, for: "phase") else { return }
        switch phase {
        case .active: await steps.recheckSessions()
        case .background: await steps.scheduleBackgroundCheck()
        default: break
        }
    }
}

extension AppLifecycle {
    /// The app's steps over its shared models.
    static func live(accounts: AccountsModel, legacyImport: LegacyImportModel) -> AppLifecycle {
        AppLifecycle(steps: Steps(
            importLegacy: { await legacyImport.runAtLaunch() },
            restoreAccounts: { await accounts.restore() },
            importForAccount: { account in
                if await legacyImport.accountDidChange(to: account) { await accounts.readStoreAgain() }
            },
            recheckSessions: { await accounts.recheckUnconfirmedSessions() },
            scheduleBackgroundCheck: { await MPBackgroundScheduler.schedule() },
            evictCaches: { await evictCaches(in: .standard) },
            askNotificationPermission: { account in await MPNotificationPrompt.live.accountBecameCurrent(account) }
        ))
    }

    /// Off the main actor: the pages an earlier build saved for offline reading go (the feature is gone, #1948; legacy has
    /// none), then every area keeps to its budget.
    @concurrent nonisolated static func evictCaches(in cache: CacheDirectory) async {
        _ = cache.clear(.offlineTopics)
        _ = cache.evictAll()
    }
}
