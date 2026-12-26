// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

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

    /// Every file of `HFRClient` but `excluded`, so a write flow in a new folder is covered too.
    private func files(but excluded: [String]) throws -> [(name: String, text: String)] {
        let files = try swiftFiles(excluding: ["Session/WriteExchange.swift"] + excluded)
        #expect(files.count > 80)
        return files
    }

    /// `AQClient` reports to another service with its own uncertainty type (`AQCreateUncertainty`).
    @Test func theSendFailureRuleIsWrittenOnce() throws {
        for file in try files(but: ["AQ/AQClient.swift"]) {
            #expect(!file.text.contains(".unconfirmed(.transport("), "\(file.name) maps a send failure by hand: use WriteExchange.send")
            #expect(!file.text.contains("catch .invalidRequest"), "\(file.name) maps a send failure by hand: use WriteExchange.send")
        }
    }

    @Test func theSessionGateIsWrittenOnce() throws {
        for file in try files(but: ["Session/SessionCheckWindow.swift"]) {
            let gates = file.text.contains("health == .valid") || file.text.contains("case .valid")
            #expect(!gates, "\(file.name) gates a write by hand: use WriteExchange.confirmSession")
            #expect(
                !file.text.contains("() async throws(NetworkError) -> SessionHealth"),
                "\(file.name) declares its own check type: use SessionRefreshFlow.WriteCheck"
            )
        }
    }

    /// The `.hop` reads that remain are of pages read before or instead of a write (a form, a mark-read page, a search),
    /// not of HFR's answer to one. `PostingFlow` keeps its synchronous `confirmation(of:in:requestURL:postNumber:)` for the
    /// capture tests; its `submit` reads through `WriteAnswer.read`.
    @Test func theAnswerClassifierIsWrittenOnce() throws {
        for file in try files(but: ["Search/TopicSearchFlow.swift"]) {
            let readsAnAnswer = file.text.contains("classify(html: response.decodedText()")
            #expect(!readsAnAnswer, "\(file.name) reads a write answer by hand: use WriteAnswer.read")
            #expect(!file.text.contains("catch .notLoggedIn"), "\(file.name) drops the confirmed check by hand: use WriteAnswer.read")
        }
        for file in try files(but: ["Posting/PostingFlow.swift"]) {
            #expect(!file.text.contains("WriteAnswer.classify("), "\(file.name) skips the check drop: use WriteAnswer.read")
        }
        let posting = try #require(try files(but: []).first { $0.name.hasSuffix("Posting/PostingFlow.swift") })
        #expect(posting.text.components(separatedBy: "WriteAnswer.classify(").count == 2, "only the synchronous wrapper classifies")
    }

    /// `TopicFlagFlow.favoriteLink` keeps its own switch: it is a read before the write, whose failures are all `network`.
    @Test func theFencedSendIsSwitchedOnceForWrites() throws {
        for file in try files(but: ["Posting/PostingSession.swift", "Flags/TopicFlagFlow.swift"]) {
            #expect(!file.text.contains("FencedSend"), "\(file.name) switches a fenced send by hand: use WriteExchange.send")
        }
    }
}
