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
        let pattern = /Menu\s*[({]|\.contextMenu\s*[({]|placement:\s*\.secondaryAction/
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
            // A comment that names the modifier does not apply it.
            let body = block(in: text, from: start).split(separator: "\n", omittingEmptySubsequences: false)
                .map { line in line.range(of: "//").map { String(line[..<$0.lowerBound]) } ?? String(line) }
                .joined(separator: "\n")
            if !body.contains(modifier) { found.append(before.filter { $0 == "\n" }.count + 1) }
        }
        return found
    }

    /// The 1-based lines where a menu is declared, styled or not.
    static func declaredMenus(in text: String) -> [Int] { unstyledMenus(in: text, modifier: "\u{0}never") }

    /// The 1-based lines of a destructive button that carries an icon and is not marked red, across lines (`Button(` … `role:`).
    static func unredDestructiveIcons(in text: String) -> [Int] {
        var found: [Int] = []
        for match in text.matches(of: /role:\s*(\.destructive|SwipeEntry\.remove\.role)/) {
            let start = match.range.lowerBound
            let opening = text[..<start].range(of: "Button(", options: .backwards)?.lowerBound ?? start
            let isRemoveRole = text[match.range].contains("SwipeEntry")
            // The statement: from its `Button(` to the next button, so a `label: { Label(…, systemImage:) }` counts and a
            // neighbour's modifier does not cover this one.
            let nextButton = text[match.range.upperBound...].range(of: "Button(")?.lowerBound ?? text.endIndex
            let statement = text[opening..<min(nextButton, text.index(start, offsetBy: 600, limitedBy: text.endIndex) ?? text.endIndex)]
            guard isRemoveRole || statement.contains("systemImage:") else { continue }
            if statement.contains(destructiveModifier) || statement.contains("themedDestructive()") { continue }
            found.append(text[..<start].filter { $0 == "\n" }.count + 1)
        }
        return found
    }

    @Test func detectsAMenuWithoutTheLabelColour() {
        #expect(Self.unstyledMenus(in: "x\n.contextMenu {\n  A()\n}") == [2])
        #expect(Self.unstyledMenus(in: "Menu {\n  A().menuItemsInLabelColor()\n} label: { B() }").isEmpty)
        #expect(Self.unstyledMenus(in: "    // a Menu { is named here\n").isEmpty)
        #expect(Self.unstyledMenus(in: "ToolbarItem(placement: .secondaryAction) {\n  Button {}\n}") == [1])
        #expect(Self.unstyledMenus(in: "let m = UIMenu(title: \"\")").isEmpty)
        #expect(Self.unstyledMenus(in: "Menu {\n  // .menuItemsInLabelColor()\n  A()\n}") == [1])
        #expect(Self.unstyledMenus(in: "Menu {\n  A() // .menuItemsInLabelColor()\n}") == [1])
        #expect(Self.unstyledMenus(in: "ToolbarItem(placement: .secondaryAction, content: {\n  A()\n})") == [1])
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
        #expect(Self.unredDestructiveIcons(in: "Button(role: .destructive) {} label: { Label(\"A\", systemImage: \"x\") }") == [1])
        let neighbour = "Button(\"A\", systemImage: \"x\", role: .destructive) {}\nButton(\"B\") {}.destructiveMenuItem()"
        #expect(Self.unredDestructiveIcons(in: neighbour) == [1])
        #expect(Self.unredDestructiveIcons(in: "Button(\n \"A\",\n systemImage: \"trash\",\n role: .destructive\n) {}") == [4])
    }

    @Test func aDestructiveEntryWithAnIconIsRedInTheMenus() throws {
        // Only the files that declare a menu (or the shared flag buttons, whose `remove` is a menu entry and a swipe button): a toolbar
        // button, a swipe or a form row elsewhere is not a menu entry.
        let offenders = try Self.sources().filter {
            $0.file == "Navigation/TopicListView+FlagButtons.swift" || !Self.declaredMenus(in: $0.text).isEmpty
        }
        .flatMap { source in Self.unredDestructiveIcons(in: source.text).map { "\(source.file):\($0)" } }
        #expect(offenders.isEmpty, "add .destructiveMenuItem() so the icon is red like the label: \(offenders)")
    }
}
