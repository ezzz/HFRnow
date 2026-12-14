import Foundation
import Testing

/// #1540: a section's header and footer go through `ThemedSection`, one shared section for Réglages and the forms (the dense
/// look's rows, #1107). The table look's band it was written for went with the gallery themes (#1900).
struct ThemedSectionSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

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
            "Root/RootSidebarView.swift": "sidebar (#572)"
        ]
        let offenders = try Self.sources().filter { exempt[$0.file] == nil }
            .flatMap { source in Self.handBuiltSections(in: source.text).map { "\(source.file):\($0)" } }
        #expect(offenders.isEmpty, "use ThemedSection: \(offenders)")
    }
}
