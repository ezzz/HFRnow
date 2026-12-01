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
    /// Sections that keep `themedSectionHeader()` by hand, with the reason: their rows are not `ThemedRows` (the list's
    /// `listLookRows()` themes them, so `ThemedSection` would theme each row twice), and their list is not Réglages or a form.
    private static let exempt: [String: String] = [
        "Accounts/AccountsView.swift": "footer of a `listLookRows()` list",
        "Profile/UserProfileView.swift": "headers of a `listLookRows()` list, with `densityHeaderMargin()`",
        "Root/RootSidebarView.swift": "sidebar list, implicit list style (#572)"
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
            line.contains("themedSectionHeader()") ? index + 1 : nil
        }
    }

    @Test func detectsAHandStyledHeader() {
        #expect(Self.handStyledLines(in: "} header: {\n  Text(\"A\").themedSectionHeader()\n}") == [2])
        #expect(Self.handStyledLines(in: "ThemedSection(\"A\") {}").isEmpty)
    }

    @Test func onlyTheSharedFileAndTheExemptListStyleASectionByHand() throws {
        let offenders = try Self.sources().filter { $0.file != Self.sharedFile && Self.exempt[$0.file] == nil }
            .flatMap { source in Self.handStyledLines(in: source.text).map { "\(source.file):\($0)" } }
        #expect(offenders.isEmpty, "use ThemedSection(_:footer:content:) or ThemedSection(header:footer:content:): \(offenders)")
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
