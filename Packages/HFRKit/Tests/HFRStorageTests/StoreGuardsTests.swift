// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import Testing
@testable import HFRStorage

/// #1184: the pseudo lists follow the small stores' load rules (`SmallStoreState`): the version is read first and an empty
/// account is refused.
@Suite struct StoreGuardsTests {
    private static let cuisine = TopicID(category: .forum(13), topic: 28563)

    private func file(holding text: String, named name: String) throws -> (URL, URL) {
        let directory = URL.temporaryDirectory.appending(path: "StoreGuards-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: name)
        try Data(text.utf8).write(to: url)
        return (directory, url)
    }

    // MARK: Formats (pinned before any change)

    /// The v1 pseudo-list file as the released builds write it: the legacy entry keys, blocklists by account key.
    @Test func readsTheVersion1PseudoListFile() async throws {
        let text = #"{"allowlist":[{"alias":"","mode":0,"word":"Ami"}],"#
            + #""blocklists":{"user1":[{"alias":"","mode":0,"word":"Spam"}]},"version":1}"#
        let (directory, url) = try file(holding: text, named: "lists.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PseudoListStore(persistence: FilePseudoListPersistence(fileURL: url))
        #expect(await store.blocklist(for: "user1").map(\.pseudo) == ["Spam"])
        #expect(await store.allowlist().map(\.pseudo) == ["Ami"])
    }

    // MARK: Version first

    /// A newer file whose shape changed is "update the app", not "file damaged".
    @Test func newerPseudoListVersionWithAnotherShapeIsReportedAsNewer() async throws {
        let (directory, url) = try file(holding: #"{"version":2,"lists":{}}"#, named: "lists.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PseudoListStore(persistence: FilePseudoListPersistence(fileURL: url))
        #expect(await store.loadFailure() == .unsupportedVersion(2))
    }

    /// Every format starts at 1: a lower number is no file this code or an older one wrote.
    @Test func aVersionBelowOneIsUnreadable() async throws {
        let (directory, url) = try file(holding: #"{"version":0,"blocklists":{},"allowlist":[]}"#, named: "lists.json")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PseudoListStore(persistence: FilePseudoListPersistence(fileURL: url))
        guard case .loadFailed? = await store.loadFailure() else {
            Issue.record("expected loadFailed")
            return
        }
    }

    // MARK: Empty account

    /// A draft belongs to an account; removing one stays possible whatever the key.
    @Test(arguments: ["", "\u{200B}"])
    func anEmptyAccountIsRefusedForADraft(_ account: String) async throws {
        let persistence = InMemoryDraftPersistence()
        let store = DraftStore(persistence: persistence)
        await #expect(throws: DraftError.emptyAccount) { try await store.save("x", for: .legacyGlobal, account: account) }
        await #expect(throws: DraftError.emptyAccount) {
            try await store.archiveReply("x", topic: Self.cuisine, source: .quickReply, account: account)
        }
        try await store.save("", for: .legacyGlobal, account: account)
        #expect(persistence.document?.drafts.isEmpty != false)
    }

    @Test(arguments: ["", "\u{200B}"])
    func anEmptyAccountIsRefusedForABlocklist(_ account: String) async {
        let persistence = InMemoryPseudoListPersistence()
        let store = PseudoListStore(persistence: persistence)
        await #expect(throws: SmallStoreError.emptyAccount) { try await store.block("Spam", account: account) }
        #expect(persistence.document == nil)
    }
}
