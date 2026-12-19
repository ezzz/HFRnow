import Foundation

// New in SwiftHFR (#1950): legacy keeps the reading position in memory only (`MessagesView.swift:796-801` @ 87fe0d1c), so after
// an upgrade the state legacy has is « none stored ».
/// The removal, at every launch, of the reading positions earlier builds wrote (LOT-090): the whole `Positions` folder of
/// Application Support, `positions.json` and any `.corrupt` copy set aside beside it. Nothing reads them any more, and account
/// deletion no longer erases them (LOT-157), so they go for every account at once. Idempotent: a missing folder is nothing to do.
enum RetiredReadingPositionsPurge {
    /// The folder earlier builds wrote (`LiveReaderPositionRecorder`, `Positions/positions.json`).
    static var folder: URL { URL.applicationSupportDirectory.appending(path: "Positions", directoryHint: .isDirectory) }

    /// Deletes `folder` with what it holds. Every error is ignored (nothing there, a locked device): the next launch tries
    /// again, and nothing throws.
    static func run(folder: URL = folder) {
        try? FileManager.default.removeItem(at: folder)
    }

    /// `run()` off the main thread, at utility priority, so the launch never waits on the disk.
    static func runInBackground() {
        Task.detached(priority: .utility) { run() }
    }
}
