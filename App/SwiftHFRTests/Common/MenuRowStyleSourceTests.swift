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
        #expect(plus.contains(".padding(.vertical, "))
        #expect(plus.contains("ListLook.current(experimental)"))
        #expect(!plus.contains("@Environment(\\.listLook)"))
        #expect(plus.contains("if !entry.isDestructive { MenuRowChevron() }"))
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

    /// The fold indicator of a category is one component too: the folded-categories rows (#1791) drew their own chevron.
    @Test func categoryFoldsUseTheSharedFoldChevron() throws {
        for file in ["Navigation/TopicListView.swift", "Navigation/FoldedCategoriesSection.swift"] {
            let text = try Self.text(file)
            #expect(text.contains("SectionFoldChevron(isCollapsed: "), "\(file)")
            #expect(!text.contains("\"chevron.right\""), "\(file)")
        }
    }

    @Test func categoriesRowsShowTheSharedChevron() throws {
        let forums = try Self.text("Navigation/ForumListView.swift")
        #expect(forums.contains("if selectionIsTransient { MenuRowChevron() }"))
        #expect(!forums.contains("horizontalSizeClass"))
    }
}
