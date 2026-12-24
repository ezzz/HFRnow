import Foundation
@testable import SwiftHFR
import Testing

/// #1950: the positions file earlier builds wrote leaves the device at launch, and a second run finds nothing to do.
struct RetiredReadingPositionsPurgeTests {
    @Test func theFolderEarlierBuildsWroteIsTheOneRemoved() {
        #expect(RetiredReadingPositionsPurge.folder.lastPathComponent == "Positions")
        #expect(RetiredReadingPositionsPurge.folder.deletingLastPathComponent() == URL.applicationSupportDirectory)
    }

    @Test func thePositionsAndTheirCorruptCopyGoAndASecondRunIsHarmless() throws {
        let root = URL.temporaryDirectory.appending(path: "positions-purge-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = root.appending(path: "Positions", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"version":1,"accounts":{}}"#.utf8).write(to: folder.appending(path: "positions.json"))
        try Data("x".utf8).write(to: folder.appending(path: "positions.json.corrupt"))
        let sibling = root.appending(path: "Drafts.json")
        try Data("keep".utf8).write(to: sibling)

        RetiredReadingPositionsPurge.run(folder: folder)
        RetiredReadingPositionsPurge.run(folder: folder)

        #expect(!FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)))
        #expect(FileManager.default.fileExists(atPath: sibling.path(percentEncoded: false)))
    }
}
