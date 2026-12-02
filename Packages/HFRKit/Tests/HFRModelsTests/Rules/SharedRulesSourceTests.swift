import Foundation
import Testing

/// #1552: the pseudo key, the forum-origin check and the canonical topic path live once, in `HFRModels/Rules`. A new copy in
/// another module fails here, with the file it is in (LESSONS 61).
@Suite struct SharedRulesSourceTests {
    private static let sources = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Sources")

    /// Every `.swift` file under `Sources`, as its path relative to `Sources` and its text.
    private static func files() throws -> [(path: String, text: String)] {
        let root = sources.path(percentEncoded: false)
        let walker = try #require(FileManager.default.enumerator(atPath: root))
        return try walker.compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") }.sorted().map { path in
            (path, try String(contentsOf: sources.appending(path: path), encoding: .utf8))
        }
    }

    private static func offenders(_ matches: (String) -> Bool, allowed: Set<String> = []) throws -> [String] {
        try files().filter { matches($0.text) && !allowed.contains($0.path) }.map(\.path)
    }

    @Test func formatCharactersAreRemovedOnlyByPseudoKey() throws {
        let found = try Self.offenders { $0.contains("generalCategory != .format") || $0.contains("generalCategory == .format") }
        #expect(found == ["HFRModels/Rules/PseudoKey.swift"], "a second pseudo rule: \(found)")
    }

    /// `https` + the forum host in one file is a hand-written origin check. The three allowed files resolve a link (they accept
    /// `http` and upgrade it), they do not decide where the session may go.
    @Test func originIsCheckedOnlyByForumOrigin() throws {
        let found = try Self.offenders({ text in
            let names = text.contains("forumHost") || text.contains("\"forum.hardware.fr\"") || text.contains("ForumOrigin.host")
            return text.contains("== \"https\"") && names
        }, allowed: [
            "HFRModels/Rules/ForumOrigin.swift", "HFRParsing/Core/HFRURL.swift", "HFRParsing/Links/HFRLinkRoute+Target.swift"
        ])
        #expect(found.isEmpty, "a hand-written forum-origin check, use ForumOrigin.isForumPage: \(found)")
    }

    /// The `sujet_<topic>_<page>.htm` shape is read by `CanonicalTopicPath`. The allowed files read something else: the last
    /// path component of a served URL, slug optional (`TopicPageLocation`), a link to route with its forum name
    /// (`HFRLinkRoute+Routing`), a name checked against a known topic (`PollVoteFlow`).
    @Test func topicPathIsParsedOnlyByCanonicalTopicPath() throws {
        let found = try Self.offenders({ text in
            text.split(separator: "\n").contains { line in
                !line.drop { $0 == " " }.hasPrefix("//") && line.contains("sujet_")
            }
        }, allowed: [
            "HFRModels/Rules/CanonicalTopicPath.swift", "HFRNetwork/Fetchers/TopicPageLocation.swift",
            "HFRParsing/Links/HFRLinkRoute+Routing.swift", "HFRClient/Polls/PollVoteFlow.swift"
        ])
        #expect(found.isEmpty, "a second parser of sujet_<topic>_<page>.htm, use CanonicalTopicPath: \(found)")
    }

    /// A `positiveInteger` of a module's own: `HFRURL` forwards to `PositiveInteger`, the AQ list parser adds the field name to
    /// the error it throws. Other digit checks allow a zero or refuse a leading one: they read another rule.
    @Test func positiveIntegerIsDefinedOnlyByPositiveInteger() throws {
        let allowed: Set = ["HFRParsing/Core/HFRURL.swift", "HFRParsing/AQ/AQAlertListParser.swift"]
        let found = try Self.offenders({ $0.contains("func positiveInteger(") }, allowed: allowed)
        #expect(found.isEmpty, "a second positive-integer reader, use PositiveInteger.parse: \(found)")
    }

    /// `QueryParameter.single` is the one « exactly once » reader.
    @Test func singleQueryParameterIsDefinedOnce() throws {
        let signature = "func single(_ name: String, in items: [URLQueryItem])"
        let found = try Self.offenders({ $0.contains(signature) }, allowed: ["HFRModels/Rules/QueryParameter.swift"])
        #expect(found.isEmpty, "a second single-parameter reader, use QueryParameter.single: \(found)")
    }
}
