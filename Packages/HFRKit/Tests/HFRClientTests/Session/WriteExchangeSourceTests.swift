import Foundation
import Testing

/// #1544, rule of #836 (one family, one copy): the steps every write shares are written once in `WriteExchange`. A new
/// copy of the session gate, of the send's failure rule or of the answer classifier in a write flow is caught here.
@Suite struct WriteExchangeSourceTests {
    private static let sources = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Sources/HFRClient", directoryHint: .isDirectory)

    private func swiftFiles(excluding excluded: [String]) throws -> [(name: String, text: String)] {
        let enumerator = try #require(FileManager.default.enumerator(at: Self.sources, includingPropertiesForKeys: nil))
        return try enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }.compactMap { url in
            let name = String(url.path(percentEncoded: false).dropFirst(Self.sources.path(percentEncoded: false).count))
            guard !excluded.contains(where: { name.hasSuffix($0) }) else { return nil }
            return (name, try String(contentsOf: url, encoding: .utf8))
        }
    }

    /// The write flows: the rules below hold in every one of them.
    private static let writeFlows = [
        "Flags/", "MPDelete/", "Polls/", "Posting/", "Alert/"
    ]

    private func writeFlowFiles() throws -> [(name: String, text: String)] {
        let files = try swiftFiles(excluding: ["Session/WriteExchange.swift"])
            .filter { file in Self.writeFlows.contains { file.name.hasPrefix($0) } }
        #expect(files.count > 20)
        return files
    }

    @Test func theSendFailureRuleIsWrittenOnce() throws {
        for file in try writeFlowFiles() {
            #expect(!file.text.contains(".unconfirmed(.transport("), "\(file.name) maps a send failure by hand: use WriteExchange.send")
            #expect(!file.text.contains("catch .invalidRequest"), "\(file.name) maps a send failure by hand: use WriteExchange.send")
        }
    }

    @Test func theSessionGateIsWrittenOnce() throws {
        for file in try writeFlowFiles() {
            #expect(!file.text.contains("health == .valid"), "\(file.name) gates a write by hand: use WriteExchange.confirmSession")
            #expect(
                !file.text.contains("() async throws(NetworkError) -> SessionHealth"),
                "\(file.name) declares its own check type: use SessionRefreshFlow.WriteCheck"
            )
        }
    }

    /// The `.hop` reads that remain in the flows are of pages read before a write (a form, a mark-read page), not of
    /// HFR's answer to one.
    @Test func theAnswerClassifierIsWrittenOnce() throws {
        for file in try writeFlowFiles() {
            #expect(!file.text.contains("response.isRedirect"), "\(file.name) reads a write answer by hand: use WriteAnswer.read")
            let readsAnAnswer = file.text.contains("classify(html: response.decodedText()")
            #expect(!readsAnAnswer, "\(file.name) reads a write answer by hand: use WriteAnswer.read")
            #expect(!file.text.contains("catch .notLoggedIn"), "\(file.name) drops the confirmed check by hand: use WriteAnswer.read")
        }
    }

    /// `TopicFlagFlow.favoriteLink` keeps its own switch: it is a read before the write, whose failures are all `network`.
    @Test func theFencedSendIsSwitchedOnceForWrites() throws {
        let owners = ["Session/WriteExchange.swift", "Posting/PostingSession.swift", "Flags/TopicFlagFlow.swift"]
        for file in try swiftFiles(excluding: owners) {
            #expect(!file.text.contains("FencedSend"), "\(file.name) switches a fenced send by hand: use WriteExchange.send")
        }
    }
}
