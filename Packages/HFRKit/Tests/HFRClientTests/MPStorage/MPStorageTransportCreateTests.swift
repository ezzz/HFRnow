// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright © 2026 github.com/francoisgn and the SwiftHFR contributors

import Foundation
import HFRModels
import HFRNetwork
import Testing
@testable import HFRClient

/// Creating the storage document through the new-MP form (`R45b` -> `W10`), with and without the search before the POST.
struct MPStorageTransportCreateTests {
    static let stamp = MPStorageTransportWriteTests.stamp

    @Test func anExistingThreadIsReadNotCreated() async throws {
        let outcome = await MPStorageHarness.run(
            [try MPStorageCapture.list("R13u1"), try MPStorageCapture.threadPage(), try MPStorageCapture.threadPage(),
                try MPStorageCapture.editForm()]
        ) { transport, session throws(MPStorageTransportError) in
            try await transport.create(stamp: Self.stamp, through: session)
        }
        guard case .existing(let snapshot) = outcome.value else {
            Issue.record("expected the existing thread, got \(outcome.result)")
            return
        }
        #expect(snapshot.text == MPStorageCapture.storedText)
        #expect(outcome.posts.isEmpty)
    }

    @Test func aMissingThreadIsCreatedThroughTheNewMPForm() async throws {
        let outcome = await MPStorageHarness.run(
            [
                try MPStorageCapture.list("R13a"), try PostingCapture.form("R45b"), try PostingCapture.answer("W10"),
                try MPStorageCapture.list("R13u1"), try MPStorageCapture.threadPage(), try MPStorageCapture.threadPage(),
                try MPStorageCapture.editForm()
            ]
        ) { transport, session throws(MPStorageTransportError) in
            try await transport.create(stamp: Self.stamp, through: session)
        }
        guard case .created(let snapshot) = outcome.value else {
            Issue.record("expected a created thread, got \(outcome.result)")
            return
        }
        #expect(snapshot.location.post == MPStorageCapture.post)
        // Search, form, POST, search again (list, then the candidate's first page, #1200 P1), thread page, edit form: never
        // a POST before the first search.
        #expect(outcome.requests.map(\.method) == [.get, .get, .post, .get, .get, .get, .get])
        #expect(outcome.requests[1].url == (try HFREndpoint.newPrivateMessageForm(to: MPStorageDocument.recipient).url))
        #expect(outcome.requests[1].timeout == 10)
        #expect(outcome.posts.first?.url.absoluteString == "https://forum.hardware.fr/bddpost.php?config=hfr.inc")
        #expect(outcome.postField("dest") == MPStorageDocument.recipient)
        #expect(outcome.postField("sujet") == MPStorageDocument.subject)
        let posted = try #require(outcome.postField("content_form"))
        #expect(posted == (try MPStorageCodec.encodeForWriting(MPStorageTransport.emptyDocument(stamp: Self.stamp))))
    }

    @Test("#1395: a creation after a fresh empty search skips the first walk of the list")
    func aFreshSearchIsNotRepeatedBeforeThePOST() async throws {
        let outcome = await MPStorageHarness.run(
            [
                try PostingCapture.form("R45b"), try PostingCapture.answer("W10"),
                try MPStorageCapture.list("R13u1"), try MPStorageCapture.threadPage(), try MPStorageCapture.threadPage(),
                try MPStorageCapture.editForm()
            ]
        ) { transport, session throws(MPStorageTransportError) in
            try await transport.create(stamp: Self.stamp, searching: false, through: session)
        }
        guard case .created = outcome.value else {
            Issue.record("expected a created thread, got \(outcome.result)")
            return
        }
        // Form, POST, then the search after it (list, candidate page), thread page, edit form.
        #expect(outcome.requests.map(\.method) == [.get, .post, .get, .get, .get, .get])
    }

    @Test("W440a: a storage creation is answered by the ordinary new-MP success")
    func theCapturedStorageCreationAnswerIsASuccess() async throws {
        let outcome = await MPStorageHarness.run(
            [
                try MPStorageCapture.list("R13a"), try PostingCapture.form("R45b"), try PostingCapture.answer("W440a"),
                try MPStorageCapture.list("R13u1"), try MPStorageCapture.threadPage(), try MPStorageCapture.threadPage(),
                try MPStorageCapture.editForm()
            ]
        ) { transport, session throws(MPStorageTransportError) in
            try await transport.create(stamp: Self.stamp, through: session)
        }
        guard case .created = outcome.value else {
            Issue.record("expected a created thread, got \(outcome.result)")
            return
        }
        #expect(outcome.posts.count == 1)
    }

    @Test func aConfirmedCreationTheListDoesNotShowIsReported() async throws {
        let outcome = await MPStorageHarness.run(
            [
                try MPStorageCapture.list("R13a"), try PostingCapture.form("R45b"), try PostingCapture.answer("W10"),
                try MPStorageCapture.list("R13a")
            ]
        ) { transport, session throws(MPStorageTransportError) in
            try await transport.create(stamp: Self.stamp, through: session)
        }
        #expect(outcome.error == .notFoundAfterCreation)
        #expect(outcome.posts.count == 1)
    }

    @Test func theEmptyDocumentIsLegacysTemplate() throws {
        // `R60b` holds the document legacy's template created (`MPStorage.m:740`), every level stamped at one instant.
        let legacy = try MPStorageTransportWriteTests.stored()
        let instant = try #require(legacy.lastUpdate)
        let ours = MPStorageTransport.emptyDocument(stamp: MPStorageStamp(date: instant))
        #expect(ours == legacy)
    }
}
