// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import Testing

/// #1550, rule of #836 (one family, one copy): a page read in a probe seeded from the account's cookies, with its
/// stale-session verdict, is written once in `AccountProbe`; the endpoint builders say what they throw, so no caller
/// rebuilds a `NetworkError` from an untyped one. A new copy of either is caught here.
@Suite struct AccountProbeSourceTests {
    private static let packageSources = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Sources", directoryHint: .isDirectory)

    private func swiftFiles(in module: String) throws -> [(name: String, text: String)] {
        let root = Self.packageSources.appending(path: module, directoryHint: .isDirectory)
        let enumerator = try #require(FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil))
        let files = try enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }.map { url in
            (String(url.path(percentEncoded: false).dropFirst(root.path(percentEncoded: false).count)),
             try String(contentsOf: url, encoding: .utf8))
        }
        #expect(files.count > 20)
        return files
    }

    /// `SessionRefreshFlow` reads its profile page in a probe whose cookies it may adopt (LOT-044), and `LoginFlow` validates
    /// a login in an empty probe it then installs (LOT-043): neither is a read-only probe of the account. `SmileyLookupFlow`
    /// may have no account at all (a forum session then), which `AccountProbe.Source` does not model.
    @Test func theProbeReadIsWrittenOnce() throws {
        let allowed = ["Session/AccountProbe.swift", "Session/SessionRefreshFlow.swift", "Session/StaleSessionAnswer.swift"]
        let ownProbes = ["Session/AccountProbe.swift", "Session/SessionRefreshFlow.swift", "Login/LoginFlow.swift",
                         "Smileys/SmileyLookupFlow.swift"]
        for file in try swiftFiles(in: "HFRClient") {
            if !allowed.contains(where: { file.name.hasSuffix($0) }) {
                #expect(
                    !file.text.contains("StaleSessionAnswer.matches("),
                    "\(file.name) reads the stale-session page by hand: use AccountProbe"
                )
                #expect(!file.text.contains("confirmStaleSession("), "\(file.name) confirms a stale session by hand: use AccountProbe")
            }
            if !ownProbes.contains(where: { file.name.hasSuffix($0) }) {
                #expect(!file.text.contains(".probe(cookies:"), "\(file.name) builds its own probe: use AccountProbe.Source")
            }
        }
    }

    @Test func noCallerRebuildsAnEndpointError() throws {
        for module in ["HFRClient", "HFRNetwork"] {
            for file in try swiftFiles(in: module) {
                #expect(
                    file.text.firstMatch(of: /catch\s+let\s+\w+\s+as\s+NetworkError/) == nil,
                    "\(module)/\(file.name) rebuilds a typed error"
                )
                #expect(!file.text.contains("could not be built\")"), "\(module)/\(file.name) invents a builder failure")
                #expect(!file.text.contains("() throws -> HTTPRequest"), "\(module)/\(file.name) erases a builder's error type")
            }
        }
        for file in try swiftFiles(in: "HFRNetwork") where file.name.hasPrefix("Endpoints/HFREndpoint") {
            #expect(!file.text.contains(") throws -> "), "\(file.name) has a builder that does not say what it throws")
        }
    }

    @Test func thePollsShareOneErrorAndOneMapper() throws {
        let files = try swiftFiles(in: "HFRClient")
        let enums = files.filter {
            $0.text.contains("public enum MPUnreadPollError") || $0.text.contains("public enum FlaggedTopicsPollError")
        }
        #expect(enums.isEmpty, "the two polls throw one error type")
        let flow = try #require(files.first { $0.name.hasSuffix("Updates/CheckUpdatesFlow.swift") })
        #expect(flow.text.components(separatedBy: "case .sessionExpired(let reason): return .failed(").count == 2, "one outcome mapper")
        let restFailures = files.filter { $0.text.contains("enum RESTFailure") }
        #expect(restFailures.count == 1, "one RESTFailure")
    }
}
