import BackgroundTasks
import Foundation
import HFRStorage
import OSLog

// Port of HFRswift/Swift/MPBackgroundService.swift (taskIdentifier, scheduleAppRefresh) @ 87fe0d1c. Differences: the
// earliest date is the "Vérifier les messages" interval instead of 60 s, and Jamais cancels the request; the handler is
// SwiftUI's `.backgroundTask(.appRefresh)` in `SwiftHFRApp` instead of `BGTaskScheduler.register` (GAP-190).
/// Schedules the background MP check (LOT-140).
enum MPBackgroundScheduler {
    /// The legacy identifier (`MPBackgroundService.swift:15`, `HFRswift/Info.plist:5-8`), in `Info-Keys.plist` too.
    static let taskIdentifier = "com.hfrplus.refresh_mp"

    private static let log = Logger(subsystem: "SwiftHFR", category: "MPBackgroundScheduler")

    /// The earliest date of the next check, or nil for Jamais (operator: a minimum, iOS picks the real moment).
    static func earliestBeginDate(for interval: MPCheckInterval, now: Date) -> Date? {
        interval.seconds.map(now.addingTimeInterval)
    }

    /// Submits the next check per the setting, replacing a pending one; cancels it for Jamais.
    static func schedule(settings: any SettingsStore = UserDefaultsSettingsStore(), now: Date = .now) async {
        guard let date = earliestBeginDate(for: settings.value(for: SettingKey.mpCheckInterval), now: now) else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskIdentifier)
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = date
        do {
            // `submitTaskRequest` is iOS 27.0+ (the minimum is 26, #1688); the synchronous `submit` exists since iOS 13.
            // `#if IOS27_SDK` (Shared.xcconfig, #1740): the iOS 26 SDK does not declare it, so `#available` alone would not compile there.
            #if IOS27_SDK
            if #available(iOS 27, *) {
                try await BGTaskScheduler.shared.submitTaskRequest(request)
            } else {
                try BGTaskScheduler.shared.submit(request)
            }
            #else
            try BGTaskScheduler.shared.submit(request)
            #endif
        } catch {
            // The simulator, or background refresh turned off for the app: nothing to tell the member here.
            log.error("Background MP check not scheduled")
        }
    }
}
