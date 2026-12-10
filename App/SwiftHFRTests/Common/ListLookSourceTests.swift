import Foundation
import Testing

/// #572: one explicit list style for every native list. `listLook()` is the only place that sets it (`ListLook.swift`), so a view
/// that builds a `List` without it falls back to the implicit style, the implicit margins and no dense look (#1107). Every `List`
/// of the app calls it, or is on the allowlist below with its reason.
struct ListLookSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    /// Not part of #572's list set (Catégories, topic lists, favourites, MPs, search, filtered posts, offline, accounts,
    /// profile; the sidebar joined them in #1627): the rest are forms and sheets built from `ThemedSection`.
    private static let exempt: [String: String] = [
        "Settings/AboutView.swift": "Réglages-style forms of `ThemedSection`",
        "Polls/PollSheet.swift": "a sheet form",
        "Composer/ImageUpload/ImageUploadView.swift": "a sheet form of `ThemedSection`",
        "LegacyImport/LegacyImportSummaryView.swift": "a sheet form (`themedListScreen`)",
        "Messages/GroupParticipants.swift": "a sheet of pseudos"
    ]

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

    private static func codeLines(_ text: String) -> [Substring] {
        text.split(separator: "\n", omittingEmptySubsequences: false).filter { !$0.drop { $0 == " " }.hasPrefix("//") }
    }

    /// How many `List` the file builds (a code line that starts with `List {` or `List(`; `ForEach` and `LazyVStack` are not lists).
    static func listCount(_ text: String) -> Int {
        codeLines(text).count { $0.contains(/^\s*List(\(|\s*\{)/) }
    }

    /// How many `.listLook()` the file calls, comments left out.
    static func listLookCount(_ text: String) -> Int {
        codeLines(text).count { $0.contains(".listLook()") || $0.contains(".listLook(legacyPalette:") }
    }

    static func buildsList(_ text: String) -> Bool { listCount(text) > 0 }
    /// Every list of the file takes the look: a file with two lists and one call fails.
    static func allListsCallListLook(_ text: String) -> Bool { listLookCount(text) >= listCount(text) }

    @Test func detectsAListAndTheLook() {
        #expect(Self.buildsList("        List {\n            Text(\"a\")\n        }"))
        #expect(Self.buildsList("    List(selection: $selection) {"))
        #expect(!Self.buildsList("    let rows = ForEach(items) { Text($0) }"))
        #expect(!Self.buildsList("    // a List { in a comment's middle"))
        #expect(Self.listLookCount("}\n.listLook()\n.navigationTitle(\"a\")") == 1)
        #expect(Self.listLookCount(".listLookRows()") == 0)
        #expect(Self.listLookCount("// .listLook() in a comment") == 0)
        #expect(Self.listLookCount("}\n.listLook(legacyPalette: true)\n.navigationTitle(\"a\")") == 1) // #1846
        #expect(!Self.allListsCallListLook("List {\n}\n.listLook()\nList {\n}"))
        #expect(Self.allListsCallListLook("List {\n}\n.listLook()\nList {\n}\n.listLook()"))
    }

    /// Every list of the app takes `listLook()`: Offline was the one screen of the set that did not.
    @Test func everyListCallsListLook() throws {
        let missing = try Self.sources()
            .filter { !$0.file.hasPrefix("Experimental/") && Self.exempt[$0.file] == nil }
            .filter { !Self.allListsCallListLook($0.text) }
            .map(\.file)
        #expect(missing.isEmpty, "a List without listLook(): \(missing.joined(separator: ", "))")
    }

    /// The allowlist stays true: an exempt file still builds a `List` and still lacks `listLook()`, so a screen that adopts the look
    /// leaves the list.
    @Test func theAllowlistHoldsOnlyListsWithoutTheLook() throws {
        let sources = Dictionary(uniqueKeysWithValues: try Self.sources().map { ($0.file, $0.text) })
        for file in Self.exempt.keys.sorted() {
            let text = try #require(sources[file], "\(file) no longer exists: remove it from the allowlist")
            #expect(Self.buildsList(text) && !Self.allListsCallListLook(text), "\(file) no longer needs its exemption")
        }
    }

    /// `.listStyle(` has one production site: `ListLook.swift`.
    @Test func onlyListLookSetsTheStyle() throws {
        let sites = try Self.sources()
            .filter { !$0.file.hasPrefix("Experimental/") && $0.file != "Common/ListLook.swift" }
            .filter { $0.text.contains(".listStyle(") }
            .map(\.file)
        #expect(sites.isEmpty, "a list style set outside ListLook.swift: \(sites.joined(separator: ", "))")
    }
}
