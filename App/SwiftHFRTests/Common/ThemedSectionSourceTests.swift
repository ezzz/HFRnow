import Foundation
import Testing

/// #1540: a section's header and footer go through `ThemedSection`, so the table look's band reaches every section of Réglages and
/// of the forms. A hand-rolled `Section { … } header: { Text(…).themedSectionHeader() }` left « Sécurité », « Maintenance »…
/// plain next to « Général » with the band.
struct ThemedSectionSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static let sharedFile = "Common/ThemedList.swift"
    /// Sections that keep `themedSectionHeader()` by hand, with the reason.
    private static let exempt: [String: String] = [
        "Navigation/TopicListView.swift": "the topic list's own grouped header (a list of rows, not a Réglages or form section, #734)",
        "Navigation/FoldedCategoriesSection.swift": "the topic list's folded-categories group, drawn with the list's band header (#1791)",
        "Root/RootSidebarView.swift": "sidebar list on `listLook()`, rows themed by `listLookRow(isSelected:)` (#572, #1627)"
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

    /// The 1-based lines that style a section header or footer by hand.
    static func handStyledLines(in text: String) -> [Int] {
        text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().compactMap { index, line in
            (line.contains("themedSectionHeader()") || line.contains("themedBandHeader()")) ? index + 1 : nil
        }
    }

    /// The 1-based lines of a plain `Section { … }` that closes with a `header:` or `footer:`: the hand-built section itself.
    static func handBuiltSections(in text: String) -> [Int] {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var found: [Int] = []
        for (index, line) in lines.enumerated() {
            let indent = line.prefix { $0 == " " }
            guard line.dropFirst(indent.count) == "Section {" else { continue }
            let close = lines[(index + 1)...].first { $0.hasPrefix(indent + "}") && !$0.hasPrefix(indent + " ") }
            if let close, close.contains("} header:") || close.contains("} footer:") { found.append(index + 1) }
        }
        return found
    }

    @Test func detectsAHandBuiltSection() {
        #expect(Self.handBuiltSections(in: "  Section {\n    ThemedRows {}\n  } header: {\n  }") == [1])
        #expect(Self.handBuiltSections(in: "  ThemedSection {\n  } header: {\n  }").isEmpty)
        #expect(Self.handBuiltSections(in: "  Section {\n    x\n  }").isEmpty)
    }

    @Test func noScreenBuildsASectionWithAHeaderOrFooterByHand() throws {
        let exempt: [String: String] = [
            "Common/ThemedList.swift": "ThemedSection itself",
            "Navigation/TopicListView.swift": "topic list's own grouped header",
            "Navigation/FoldedCategoriesSection.swift": "topic list's folded-categories group (#1791)",
            "Root/RootSidebarView.swift": "sidebar (#572)",
            "Settings/Seasons/NoelSnowPile.swift": "the snow caps are a decoration, not a themed header"
        ]
        let offenders = try Self.sources().filter { exempt[$0.file] == nil }
            .flatMap { source in Self.handBuiltSections(in: source.text).map { "\(source.file):\($0)" } }
        #expect(offenders.isEmpty, "use ThemedSection: \(offenders)")
    }

    @Test func detectsAHandStyledHeader() {
        #expect(Self.handStyledLines(in: "} header: {\n  Text(\"A\").themedSectionHeader()\n}") == [2])
        #expect(Self.handStyledLines(in: "Text(\"A\").themedBandHeader()") == [1])
        #expect(Self.handStyledLines(in: "ThemedSection(\"A\") {}").isEmpty)
    }

    @Test func onlyTheSharedFileAndTheExemptListStyleASectionByHand() throws {
        let offenders = try Self.sources().filter { $0.file != Self.sharedFile && Self.exempt[$0.file] == nil }
            .flatMap { source in Self.handStyledLines(in: source.text).map { "\(source.file):\($0)" } }
        #expect(offenders.isEmpty, "use ThemedSection(_:content:footer:) or ThemedSection(content:header:footer:): \(offenders)")
    }

    @Test func theExemptFilesStillNeedTheirExemption() throws {
        let all = try Self.sources()
        for file in Self.exempt.keys {
            let source = try #require(all.first { $0.file == file }, "\(file) not found")
            #expect(!Self.handStyledLines(in: source.text).isEmpty, "\(file) no longer styles a section by hand: drop its exemption")
        }
    }

    @Test func theFooterIsNeverABand() throws {
        let shared = try #require(try Self.sources().first { $0.file == Self.sharedFile })
        #expect(shared.text.contains("footer.themedSectionHeader()"))
        #expect(!shared.text.contains("footer.themedBandHeader()"))
        #expect(shared.text.contains("header.themedBandHeader()"))
    }
}
