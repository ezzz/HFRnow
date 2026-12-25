import Foundation
import HFRModels
import HFRStorage
import OSLog

// Port of HFRswift/Swift/MPBackgroundService.swift (MPBackgroundService.performBackgroundCheck, :70-108) @ 87fe0d1c. As legacy: one
// general notification when an MP is new, no interval between two checks (#1903, #2054). Differences: the current account's stored
// session instead of the shared jar; the per-account ledger (LOT-091) instead of `nb_mp`, so an MP the app showed, or already
// announced, is not announced again; the icon badge set here too; nothing on an unknown or expired answer (GAP-190, GAP-191, GAP-192;
// docs/lots/LOT-140-background-mp-check.md).
/// One background MP check (LOT-140): the forum's count and list, the ledger's news, the notification and the badge.
struct MPBackgroundCheck: Sendable {
    /// The current (main) account; nil when none is stored. Throws when the store cannot be read.
    let currentAccount: @Sendable () throws -> Account?
    let ledger: NotificationLedgerStore
    let settings: any SettingsStore
    let forum: any MPCheckForum
    let delivery: any MPNotificationDelivering

    private static let log = Logger(subsystem: "SwiftHFR", category: "MPBackgroundCheck")

    /// Runs one check at `now`. Sends at most two requests; sends none when no account is stored or the ledger cannot be written.
    @discardableResult
    func run(now: Date = .now) async -> MPCheckOutcome {
        let outcome = await check(now: now)
        Self.log.info("MP check: \(outcome.logLabel, privacy: .public)")
        return outcome
    }

    private func check(now: Date) async -> MPCheckOutcome {
        guard let account = try? currentAccount() else { return .noAccount }
        // The check is stamped; legacy has no minimum between two checks (`MPBackgroundService.swift:70-108` @ 87fe0d1c). An
        // unreadable ledger stops here, never loops (LOT-091).
        do {
            try await ledger.markChecked(account: account.pseudo, at: now)
        } catch {
            return .ledgerUnwritable
        }
        let reading = await forum.read(as: account)
        guard let count = reading.count else { return .noInformation }
        let before = await ledger.ledger(for: account.pseudo)
        var summary = reading.page.map(MPNotificationLedger.seenSummary(of:)) ?? NotificationSummary()
        summary.unreadPrivateMessages = count
        guard let news = try? await ledger.recordNews(summary, account: account.pseudo) else {
            // Not recorded: notifying now would notify the same news again at the next run.
            return .noInformation
        }
        let announces = Self.announces(news, after: before, listWasRead: reading.page != nil)
        if announces {
            // Announced from the count alone, the list unreadable: which conversation it was is unknown, so the next list read is a new
            // baseline, not news of the same MP. A failed write costs that second notification, no more.
            if reading.page == nil { _ = try? await ledger.forgetThreads(account: account.pseudo) }
            await delivery.announceNewMessage()
        }
        await delivery.setBadge(settings.value(for: SettingKey.privateMessageBadge) ? count : 0)
        return .checked(notifications: announces ? 1 : 0)
    }

    /// Whether an MP is new since `before`: a conversation that became unread, when the list was read now and before; else the count
    /// that went up from a recorded one, legacy's rule (`:93-101`). A reply in a conversation recorded unread, on page 1 or pushed off
    /// it since, is news only if the count went up too: still unread, legacy's count does not move. A first check has nothing to compare
    /// with and says nothing.
    static func announces(_ news: NotificationNews, after before: NotificationLedger, listWasRead: Bool) -> Bool {
        if listWasRead, let known = before.unreadThreads {
            if news.newThreads.contains(where: { !known.contains($0) }) { return true }
            return !news.newThreads.isEmpty && news.newPrivateMessages > 0
        }
        return before.unreadPrivateMessages != nil && news.newPrivateMessages > 0
    }
}

extension MPBackgroundCheck {
    /// The check the app runs: the Keychain accounts, the device's ledger, the settings, the forum, the notification center.
    static let live = MPBackgroundCheck(
        currentAccount: { try LiveCredentials.store.load().main },
        ledger: MPNotificationLedger.live,
        settings: UserDefaultsSettingsStore(),
        forum: LiveMPCheckForum(),
        delivery: MPNotificationCenter()
    )
}
