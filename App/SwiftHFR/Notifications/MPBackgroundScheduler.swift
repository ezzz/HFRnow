import BackgroundTasks
import Foundation
import OSLog

// Port of HFRswift/Swift/MPBackgroundService.swift (taskIdentifier, scheduleAppRefresh, `:15, 35-44`) @ 87fe0d1c. Differences: the
// handler is SwiftUI's `.backgroundTask(.appRefresh)` in `SwiftHFRApp` instead of `BGTaskScheduler.register` (GAP-190).
/// Schedules the background MP check (LOT-140).
enum MPBackgroundScheduler {
    /// The legacy identifier (`MPBackgroundService.swift:15`, `HFRswift/Info.plist:5-8`), in `Info-Keys.plist` too.
    static let taskIdentifier = "com.hfrplus.refresh_mp"
    /// Legacy's earliest date, 60 s from now (`MPBackgroundService.swift:37`); iOS picks the real moment.
    static let earliestDelay: TimeInterval = 60

    private static let log = Logger(subsystem: "SwiftHFR", category: "MPBackgroundScheduler")

    /// The earliest date of the next check.
    static func earliestBeginDate(now: Date) -> Date {
        now.addingTimeInterval(earliestDelay)
    }

    /// Submits the next check, replacing a pending one.
    static func schedule(now: Date = .now) async {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = earliestBeginDate(now: now)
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
