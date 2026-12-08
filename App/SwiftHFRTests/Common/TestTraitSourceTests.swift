import Foundation
import Testing

/// #1740: the PR checks build the test target with Xcode 26, whose Swift refuses main-actor state read in a test trait (a trait's
/// closure is `Sendable` and nonisolated): `.enabled(if: UIDevice.current…)` failed the whole test build, one file at a time, as each
/// new hosted test brought it back. A trait reads the device through `TestDevice` instead.
struct TestTraitSourceTests {
    /// This file quotes the forbidden form in its own detection test.
    private static let ownFile = URL(fileURLWithPath: #filePath)
    private static let testSources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()

    /// Main-actor singletons a test trait must not read directly.
    private static let mainActorReads = ["UIDevice.current", "UIApplication.shared", "UIScreen.main"]

    /// The 1-based lines of a `@Test(`, `@Suite(`, `.enabled(if:`, `.disabled(if:` or `arguments:` that read one of them.
    static func offendingLines(in text: String) -> [Int] {
        text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().compactMap { index, line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.hasPrefix("//") else { return nil }
            let isTrait = trimmed.hasPrefix("@Test(") || trimmed.hasPrefix("@Suite(")
                || trimmed.contains(".enabled(if:") || trimmed.contains(".disabled(if:") || trimmed.contains("arguments:")
            return isTrait && mainActorReads.contains { line.contains($0) } ? index + 1 : nil
        }
    }

    @Test func detectsAMainActorReadInATrait() {
        #expect(Self.offendingLines(in: "@Test(.enabled(if: UIDevice.current.userInterfaceIdiom == .phone))") == [1])
        #expect(Self.offendingLines(in: "a\n@Suite(.disabled(if: UIApplication.shared.isIdleTimerDisabled))") == [2])
        #expect(Self.offendingLines(in: "@Test(.enabled { await TestDevice.isPhone })").isEmpty)
        #expect(Self.offendingLines(in: "let isPhone = UIDevice.current.userInterfaceIdiom == .phone").isEmpty)
    }

    @Test func noTestTraitReadsMainActorState() throws {
        let enumerator = try #require(FileManager.default.enumerator(at: Self.testSources, includingPropertiesForKeys: nil))
        var offenders: [String] = []
        for case let url as URL in enumerator
        where url.pathExtension == "swift" && url.lastPathComponent != Self.ownFile.lastPathComponent {
            let text = try String(contentsOf: url, encoding: .utf8)
            offenders += Self.offendingLines(in: text).map { "\(url.lastPathComponent):\($0)" }
        }
        #expect(offenders.isEmpty, "read it through TestDevice in an `.enabled { await … }` trait: \(offenders)")
    }
}
