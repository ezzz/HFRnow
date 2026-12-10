import Foundation
import Testing

/// #1826: a Release or Beta build has no path to the capture mode. Holds in every configuration, since it reads the sources: the
/// capture files are wrapped in `#if DEBUG` as a whole, and any other file names a capture symbol only inside an `#if DEBUG` block.
struct CaptureModeSourceTests {
    private static let appSources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "SwiftHFR")

    private static let captureFolder = "CaptureMode/"
    /// What only exists in a Debug build.
    private static let symbols = [
        "CaptureMode", "CaptureTransport", "CapturePages", "CapturePoster", "CaptureUploader", "simulatesLogin", ".capture(",
        "makeCapture"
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

    /// The 1-based lines of `text` that name a capture symbol outside every `#if DEBUG` block (an `#else` branch is outside).
    static func unguardedMentions(in text: String) -> [Int] {
        var stack: [Bool] = []
        var lines: [Int] = []
        for (index, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#if ") {
                stack.append(trimmed == "#if DEBUG")
            } else if trimmed.hasPrefix("#else") || trimmed.hasPrefix("#elseif") {
                if !stack.isEmpty { stack[stack.count - 1] = false }
            } else if trimmed.hasPrefix("#endif") {
                if !stack.isEmpty { stack.removeLast() }
            } else if !stack.contains(true), !trimmed.hasPrefix("//"), symbols.contains(where: { trimmed.contains($0) }) {
                lines.append(index + 1)
            }
        }
        return lines
    }

    /// Whether the first code line is `#if DEBUG` and the last is the `#endif` that closes it.
    static func isWrappedInDebug(_ text: String) -> Bool {
        let code = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.hasPrefix("//") && !$0.isEmpty }
        guard code.first == "#if DEBUG", code.last == "#endif" else { return false }
        var depth = 0
        for (index, line) in code.enumerated() {
            if line.hasPrefix("#if ") { depth += 1 }
            if line.hasPrefix("#endif") { depth -= 1 }
            if depth == 0, index < code.count - 1 { return false }
        }
        return depth == 0
    }

    // MARK: - The scanner

    @Test func theScannerSeesAnUnguardedMention() {
        #expect(Self.unguardedMentions(in: "let a = CaptureMode.isActive\n") == [1])
        #expect(Self.unguardedMentions(in: "#if DEBUG\nlet a = CaptureMode.isActive\n#endif\n").isEmpty)
        #expect(Self.unguardedMentions(in: "#if DEBUG\nx\n#else\nlet a = CaptureTransport()\n#endif\n") == [4])
        #expect(Self.unguardedMentions(in: "#if os(iOS)\nlet a = CapturePages.home\n#endif\n") == [2])
        #expect(Self.unguardedMentions(in: "#if DEBUG\n#if os(iOS)\nCaptureMode.x\n#endif\nCaptureMode.y\n#endif\nz\n").isEmpty)
        #expect(Self.unguardedMentions(in: "// the CaptureMode switch\n").isEmpty)
    }

    @Test func theWrapperCheckSeesAFileThatEndsEarly() {
        #expect(Self.isWrappedInDebug("// c\n#if DEBUG\nlet a = 1\n#endif\n"))
        #expect(!Self.isWrappedInDebug("let a = 1\n#if DEBUG\nlet b = 2\n#endif\n"))
        #expect(!Self.isWrappedInDebug("#if DEBUG\nlet a = 1\n#endif\nlet b = 2\n#if DEBUG\n#endif\n"))
        #expect(!Self.isWrappedInDebug("#if DEBUG\nlet a = 1\n#else\nlet b = 2\n#endif\nextra\n"))
    }

    // MARK: - The sources

    @Test func theCaptureFilesExistAndAreDebugOnly() throws {
        let files = try Self.sources().filter { $0.file.hasPrefix(Self.captureFolder) }
        #expect(files.count >= 5, "CaptureMode, CaptureTransport, CapturePages, AccountsModel+Capture, CaptureComposer")
        for source in files {
            #expect(Self.isWrappedInDebug(source.text), "\(source.file) is not wrapped in #if DEBUG as a whole")
        }
    }

    @Test func noOtherFileReachesItOutsideADebugBlock() throws {
        for source in try Self.sources() where !source.file.hasPrefix(Self.captureFolder) {
            #expect(Self.unguardedMentions(in: source.text) == [], "\(source.file) names the capture mode in Release")
        }
    }

    @Test func theLaunchArgumentIsReadNowhereElse() throws {
        for source in try Self.sources() where !source.file.hasPrefix(Self.captureFolder) {
            #expect(!source.text.contains("-captureMode"), "\(source.file) reads the argument")
        }
    }
}
