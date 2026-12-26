// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing

/// `HFRKitVersion.current` is `Packages/HFRKit/VERSION` (ENGINE.md §Version): a release that moves one moves the other.
struct HFRKitVersionTests {
    private static let versionFile = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // HFRModelsTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // HFRKit
        .appending(path: "VERSION")

    @Test("The constant equals the VERSION file")
    func constantMatchesVersionFile() throws {
        let file = try String(contentsOf: Self.versionFile, encoding: .utf8)
        #expect(HFRKitVersion.current == file.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    @Test("The version is MAJOR.MINOR.PATCH")
    func versionIsSemVer() {
        #expect(HFRKitVersion.current.wholeMatch(of: /(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)/) != nil)
    }
}
