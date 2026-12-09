import Foundation
import Testing

/// #897: the icons of every menu (context menus, `Menu`, the toolbars' « ⋯ » items) are drawn in the label colour and a destructive
/// entry is red, icon and label, as in legacy. SwiftUI draws a menu item's icon in the inherited tint, and the app tints every
/// screen with the accent (`appTheme`), so a menu that does not reset it shows cyan icons, the trash included.
struct MenuStyleSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    /// Where a menu is declared and the file that defines the shared styling.
    private static let sharedFile = "Common/MenuStyle.swift"
    private static let menuModifier = "menuItemsInLabelColor()"
    private static let destructiveModifier = "destructiveMenuItem()"

    private static func sources() throws -> [(file: String, text: String)] {
        let root = appSources.standardizedFileURL.path
        let enumerator = try #require(FileManager.default.enumerator(at: appSources, includingPropertiesForKeys: nil))
        var result: [(file: String, text: String)] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let file = String(url.standardizedFileURL.path.dropFirst(root.count + 1))
            result.append((file, try String(contentsOf: url, encoding: .utf8)))
        }
        return result
    }

    /// The text of the `{ … }` block that opens at or after `start` (brace-balanced), empty when there is none.
    static func block(in text: String, from start: String.Index) -> String {
        guard let open = text[start...].firstIndex(of: "{") else { return "" }
        var depth = 0
        var index = open
        while index < text.endIndex {
            if text[index] == "{" { depth += 1 }
            if text[index] == "}" {
                depth -= 1
                if depth == 0 { return String(text[open...index]) }
            }
            index = text.index(after: index)
        }
        return ""
    }

    /// The 1-based lines where a SwiftUI menu or a « ⋯ » toolbar item is declared and whose content block lacks `modifier`.
    static func unstyledMenus(in text: String, modifier: String = menuModifier) -> [Int] {
        let pattern = /Menu\s*[({]|\.contextMenu\s*[({]|placement:\s*\.secondaryAction\)/
        var found: [Int] = []
        for match in text.matches(of: pattern) {
            let start = match.range.lowerBound
            let before = text[..<start]
            // `UIMenu(`, `PagerPageMenu(`: a type that merely ends in "Menu" is not SwiftUI's `Menu`.
            if text[start...].hasPrefix("Menu"), let previous = before.last, previous.isLetter || previous == "." { continue }
            let lineStart: String.Index = before.lastIndex(of: "\n").map { text.index(after: $0) } ?? text.startIndex
            // A comment or a doc line names a menu, it does not declare one.
            let indent = text[lineStart..<start].trimmingCharacters(in: .whitespaces)
            if indent.hasPrefix("//") { continue }
            let body = block(in: text, from: start)
            if !body.contains(modifier) { found.append(before.filter { $0 == "\n" }.count + 1) }
        }
        return found
    }

    /// The 1-based lines of a destructive button that carries an icon and is not marked red.
    static func unredDestructiveIcons(in text: String) -> [Int] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        return lines.enumerated().compactMap { index, line in
            let isDestructive = line.contains("role: SwipeEntry.remove.role") || line.contains("role: .destructive")
            let hasIcon = line.contains("systemImage:") || (line.contains("role: SwipeEntry.remove.role"))
            guard isDestructive, hasIcon else { return nil }
            let window = lines[index...].prefix(8).joined(separator: "\n")
            return window.contains(destructiveModifier) || window.contains("themedDestructive()") ? nil : index + 1
        }
    }

    @Test func detectsAMenuWithoutTheLabelColour() {
        #expect(Self.unstyledMenus(in: "x\n.contextMenu {\n  A()\n}") == [2])
        #expect(Self.unstyledMenus(in: "Menu {\n  A().menuItemsInLabelColor()\n} label: { B() }").isEmpty)
        #expect(Self.unstyledMenus(in: "    // a Menu { is named here\n").isEmpty)
        #expect(Self.unstyledMenus(in: "ToolbarItem(placement: .secondaryAction) {\n  Button {}\n}") == [1])
        #expect(Self.unstyledMenus(in: "let m = UIMenu(title: \"\")").isEmpty)
    }

    @Test func everyMenuDrawsItsIconsInTheLabelColour() throws {
        let offenders = try Self.sources().filter { $0.file != Self.sharedFile }
            .flatMap { source in Self.unstyledMenus(in: source.text).map { "\(source.file):\($0)" } }
        #expect(offenders.isEmpty, "add .menuItemsInLabelColor() to the menu's content (Common/MenuStyle.swift): \(offenders)")
    }

    @Test func detectsADestructiveIconNotMarkedRed() {
        #expect(Self.unredDestructiveIcons(in: "Button(\"A\", systemImage: \"trash\", role: .destructive) {}") == [1])
        let marked = "Button(\"A\", systemImage: \"trash\", role: .destructive) {}\n  .destructiveMenuItem()"
        #expect(Self.unredDestructiveIcons(in: marked).isEmpty)
        #expect(Self.unredDestructiveIcons(in: "Button(\"A\", role: .destructive) {}").isEmpty)
    }

    @Test func aDestructiveEntryWithAnIconIsRedInTheMenus() throws {
        // The lists' own buttons (a toolbar button, a swipe, a form row) are not menu entries: only the files that declare a menu.
        let menuFiles: Set = ["Accounts/AccountsView.swift", "Navigation/TopicListView+FlagButtons.swift"]
        let offenders = try Self.sources().filter { menuFiles.contains($0.file) }
            .flatMap { source in Self.unredDestructiveIcons(in: source.text).map { "\(source.file):\($0)" } }
        #expect(offenders.isEmpty, "add .destructiveMenuItem() so the icon is red like the label: \(offenders)")
    }
}
