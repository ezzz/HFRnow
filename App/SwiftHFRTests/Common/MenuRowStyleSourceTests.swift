import Foundation
@testable import SwiftHFR
import Testing

/// #825: the Plus rows keep legacy's padding and the menu tables share one grey chevron (`MenuRowChevron`), not a copy each.
struct MenuRowStyleSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static func text(_ file: String) throws -> String {
        try String(contentsOf: appSources.appending(path: file), encoding: .utf8)
    }

    @Test func plusRowsUseTheSharedHeightAndChevron() throws {
        let plus = try Self.text("Root/PlusView.swift")
        #expect(plus.contains(".padding(.vertical, 11)"))
        #expect(plus.contains("if !entry.isDestructive { MenuRowChevron() }"))
        #expect(plus.contains("MenuRowChevron()"))
        #expect(!plus.contains("chevron.forward"))
    }

    @Test func noScreenDrawsItsOwnChevron() throws {
        let enumerator = try #require(FileManager.default.enumerator(at: Self.appSources, includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" && url.lastPathComponent != "MenuRowStyle.swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            let drawn = ["chevron.forward", "chevron.right"].contains { text.contains("Image(systemName: \"\($0)\")") }
            if drawn { offenders.append(url.lastPathComponent) }
        }
        #expect(offenders.isEmpty)
    }

    @Test func categoriesRowsShowTheSharedChevron() throws {
        #expect(try Self.text("Navigation/ForumListView.swift").contains("MenuRowChevron()"))
    }
}
